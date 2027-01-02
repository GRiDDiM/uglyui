-- UglyUI - Treasurer
-- Making money from what's in your bags:
--   * At the auction house: a panel next to the AH window. "Scan my bags" looks up the cheapest listing of
--     everything sellable in your bags (one search per item, not the whole AH), then lists each item's
--     auction value next to its vendor value with a call: AUCTION it, VENDOR it, or (nothing listed) your call.
--     "Post next" posts the best auction-worthy item just under the cheapest listing - one click per auction
--     (the game needs a real click for every post).
--   * Prices are saved for all your characters, shown in item tooltips, and the crafting helper values your
--     materials with them.
--   * At any vendor: gray junk is sold automatically.
--   * Favor crates: the Waylaid Crate + bundle that costs the least gold per Merchant's Favor.
--   * Outliers: items with plenty posted where one listing sits way under the rest - buy it, relist it.
--   * Writ scanner: pick the zones you turn Craftsman's Writs in at; it prices each writ there and the item it
--     asks for, cheapest first, and compares the zones by gold per reputation.
-- Works with both the old and the new auction house; it detects which one the game has.

local ns = UglyUI
if not ns then return end
local db
local crate   -- Favor crate finder state (filled in further down; the AH buttons use it earlier)

local M = {
    key = "treasurer",
    defaults = {
        enabled   = true,
        sellJunk  = true,     -- sell gray items at vendors
        autoRepair = true,    -- repair everything at vendors that can
        sellTab   = false,    -- new AH: post through Blizzard's Sell tab (you press its Post button) instead of directly
        dock      = "tab",    -- "tab": a Treasurer tab inside the auction house window; "side": a panel beside it
        openTab   = true,     -- open the auction house on the Treasurer tab
        skinAH    = true,     -- dress the auction house window in your UglyUI theme
        tooltip   = true,     -- "Auction: 12s (2d ago)" in tooltips
        mailGold  = true,     -- gold-in-your-mail bar over the mail window
        mailGoldChat = true,  -- ...and one chat line when the mailbox loads
        mailTake  = true,     -- "Take all gold" button on that bar
        duration  = 2,        -- 1 = 12h, 2 = 24h, 3 = 48h
        undercut  = 1,        -- copper under the cheapest listing (per item)
        postGap   = 0.5,      -- seconds between posts (raise it if the AH says you're posting too fast)
        bad       = {},       -- [itemID] = { n = times posting it froze the AH }: never posted again
        flips     = {},       -- [itemID] = true: bargains you bought to sell to a vendor (sold with the gray junk)
        bargainMin = 50,      -- only show bargains worth at least this many copper each
        bagTab    = "all",    -- which tab of your bag list is open (all, gear, cloth, leather...)
        minGain   = 5,        -- auction only if it beats the vendor by this % (after the 5% AH cut)
        tryEmpty  = true,     -- post items nobody's selling, above vendor price
        tryMult   = 3,        -- first try at this many times the vendor price (then 2x, 1.5x)
        empty     = {},       -- [itemID] = time a scan found no listings
        tries     = {},       -- [itemID] = { n = times it came back unsold, sold = unit price it sold at }
        pending   = {},       -- ["Item Name"] = { { id, unit, t }, ... } our posts waiting for a sold/expired mail
        mailSeen  = {},       -- mails already counted
        bankAlt   = {},       -- [realm] = "Name": who the mailbox button sends to
        sendTrade = false,    -- also send trade goods none of your recipes use
        mailMode  = "auction", -- what the bank-alt mail sends: "auction" or "everything"
        noMail    = {},       -- [itemID] = true: never mail it
        prices    = {},       -- [itemID] = { p = unit price, t = time seen }
        cratesAll = false,    -- Favor crates: also crates above your level
        outlierPct    = 40,   -- Outliers: the cheap listing is at least this % under the usual price
        outlierPosted = 4,    -- ...on items with at least this many up
        outlierMin    = 5000, -- ...and flipping it makes at least this much (copper)
        typical   = {},       -- [itemID] = { p = usual unit price (median of the listings), t = time seen }
        marks     = {},       -- [itemID] = "A" auction / "V" vendor / "T" try: the last scan's call (letters on bag items)
        calls     = {},       -- [itemID] = "auction" / "try" / "vendor" / "keep": what you picked by right-clicking it (beats the scan)
        bagMarks  = true,     -- show those letters on your bag items
        vendorList = true,    -- at a vendor: list of items marked vendor, with checkboxes and "Sell all marked"
        keepTools = true,     -- picks, skinning knives, hammers, rods and poles are never for sale
        vendorKeep = {},      -- [itemID] = true: unchecked in that list (stays unchecked)
        recentList = true,    -- "Recent buys" tab on that panel: your last 20 purchases, click to buy again
        recentAH   = true,    -- ...also beside the auction house when you've bought something there
        recent     = {},      -- ["Name-Realm"] = { { id, name, link, src = "vendor"/"ah", arg, qty, unit, ext, vendor, zone, t }, ... }
        shopping   = {},      -- ["Name-Realm"] = { { id, name, qty, base = bag count when added, t, from }, ... }: the shopping list
        shopAuto   = true,    -- shopping list pops up at vendors and the auction house while something's left on it
        keepGold   = 5,       -- gold the bank alt keeps for deposits when it sends the rest home
        home       = {},      -- [realm] = the character the bank alt sends gold to (whoever mailed it stuff last)
        shopAlt    = true,    -- Alt-click an item anywhere to add it to the list
        shopPoint  = nil,
        writZones  = {},      -- [zone] = true: zones picked in the writ scanner
        writPrices = {},      -- ["Item Name"] = { p = cheapest, q = how many up, id, t } or { none = true, t }: writ scanner prices
        writSort   = "profit", -- writ scanner order: "profit" (pouch - cost, best first), "total" (writ + item), "item", "rep" (gold per rep)
        writPouchJ = 70,      -- Coin Pouch estimate per writ tier, in silver (pays up to 1g / 2g50s / 6g since the Dec 8 hotfix)
        writPouchE = 175,
        writPouchA = 420,
        writQuest  = {},      -- ["Item Name"] = quest id of that writ (learned from the game; shared by your characters)
        writDone   = {},      -- ["Name-Realm"] = { ["Item Name"] = true }: writs that character has turned in
    },
}
ns.RegisterModule(M)

local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local CT = C_Container
local AH_CUT = 0.95
local STALE = 7 * 24 * 3600

local function Now() return time and time() or 0 end

local function Money(c)
    c = math.floor((c or 0) + 0.5)
    if c <= 0 then return "0|cffeda55fc|r" end
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if cp > 0 and g == 0 then out[#out + 1] = cp .. "|cffeda55fc|r" end
    return table.concat(out, " ")
end
ns.TreasurerMoney = Money

-- price ticker rows: { sym, name, price, pct } for items with a price from an earlier scan to compare to
local function Sym(name)
    local w = (name or "?"):gsub("^Scroll: ", ""):match("^[%a']+") or name or "?"
    w = w:gsub("'", ""):upper()
    if #w > 6 then w = w:sub(1, 5) end
    return w
end
function ns.TreasurerTicker(max)
    if not (db and db.treasurer and db.treasurer.prices) then return {} end
    local out = {}
    for id, e in pairs(db.treasurer.prices) do
        if e.prev and e.prev > 0 and e.p and not e.w and (Now() - (e.t or 0)) < STALE then
            local name = GII(id)
            if name then
                out[#out + 1] = { sym = Sym(name), name = name, price = e.p, pct = (e.p - e.prev) / e.prev * 100 }
            end
        end
    end
    table.sort(out, function(a, b) return math.abs(a.pct) > math.abs(b.pct) end)
    while #out > (max or 24) do table.remove(out) end
    return out
end

local function SellPrice(id) return tonumber((select(11, GII(id)))) or 0 end

-- saved auction price for one item, if we have a recent one
function ns.AHPrice(id)
    if not (db and db.treasurer.enabled) then return nil end
    local e = db.treasurer.prices[id]
    if not e then return nil end
    return e.p, Now() - (e.t or 0), (Now() - (e.t or 0)) > STALE
end

local function Remember(id, unit)
    if not (id and unit and unit > 0) then return end
    local e = db.treasurer.prices[id]
    -- the price ticker compares against the scan before: keep the old price when this one is from a new
    -- session (an hour+ later), so a few rescans in a row don't wipe out the comparison
    if e and e.p and e.p > 0 and (Now() - (e.t or 0)) > 3600 then e.prev, e.pt = e.p, e.t end
    if e and (Now() - (e.t or 0)) < STALE and unit > e.p then
        e.p = math.floor(e.p * 0.4 + unit * 0.6)   -- pricier now: blend, so one odd listing doesn't push it up
    elseif e then
        e.p = unit                                 -- cheaper listings showed up: that's the price to beat now
    else
        e = { p = unit }
        db.treasurer.prices[id] = e
    end
    e.t, e.w = Now(), nil
end
-- The whole-auction-house scans (Vendor trash, Outliers) pass thousands of items by: keep every price they see.
-- Gear comes back once per version ("of the Bear"...) and only the cheapest is kept, so for gear that's a rough price:
-- fine for a tooltip, but it never replaces your own scan of it and never decides what gets sold.
-- w = only ever seen this way (the price ticker leaves those out, it's about your own things).
local function Versions(id)
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local class = inst and select(6, inst(id))
    return class == 2 or class == 4
end
function ns.AHRough(id)
    local e = db and db.treasurer and db.treasurer.prices[id]
    return e and e.w and Versions(id) or false
end
local function RememberWide(id, unit, run)
    unit = ns.Known(unit)
    if not (id and unit and unit > 0) or (run[id] and run[id] <= unit) then return end
    run[id] = unit
    local old = db.treasurer.prices[id]
    local gear = Versions(id)
    if gear and old and not old.w and Now() - (old.t or 0) < STALE then return end
    local wide = gear or not old or old.w
    Remember(id, unit)
    db.treasurer.prices[id].w = wide or nil
    db.treasurer.empty[id] = nil
end

---------------------------------------------------------------------------
-- Your bags
---------------------------------------------------------------------------
local function NumSlots(bag) return ((CT and CT.GetContainerNumSlots) or GetContainerNumSlots)(bag) or 0 end
local function SlotInfo(bag, slot)
    if CT and CT.GetContainerItemInfo then
        local t = CT.GetContainerItemInfo(bag, slot)
        if t then return t.itemID, t.stackCount or 1, t.quality, t.isBound, t.hyperlink, t.isLocked end
        return
    end
    local _, count, locked, quality, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    return id, count or 1, quality, nil, link, locked
end

-- one entry per different sellable item: total count + where the stacks are
local function SellableItems()
    local byID, list = {}, {}
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count, quality, bound, link, locked = SlotInfo(bag, slot)
            if id and not bound and (quality or 1) >= 1 and not ns.IsTool(id) then
                local name, _, _, _, _, _, _, _, _, _, sell, classID = GII(id)
                -- skip quest items (12) and things that can't be sold at all
                if name and classID ~= 12 then
                    local e = byID[id]
                    if not e then
                        e = { id = id, name = name, link = link, count = 0, sell = sell or 0, stacks = {} }
                        byID[id] = e
                        list[#list + 1] = e
                    end
                    e.count = e.count + count
                    e.stacks[#e.stacks + 1] = { bag = bag, slot = slot, count = count, locked = locked }
                end
            end
        end
    end
    return list
end

-- the call for one item: "auction", "vendor", or "none" (nothing listed)
local TRY_STEPS = { 1, 2 / 3, 1 / 2 }   -- of the starting markup: 3x, 2x, 1.5x vendor

-- "Scroll: CWAL", "Scroll: KWYJIBO"... (made-up all-caps words, not "Scroll of Agility"): posting any of
-- them freezes Forever's auction house (Nov 2026), so they're off-limits unless you Shift-click to allow one.
-- "Scroll: KWYJIBO" style scrolls (a made-up all-caps word): some post fine, some freeze Forever's auction
-- house (Nov 2026). So each one is held back until it has posted fine once (or you Shift-click its row to allow it).
local function KnownBuggy(e)
    local name = e and e.name or ""
    if not name:match("^Scroll: %u[%u%-']+$") then return false end
    local T = db.treasurer
    return not (T.okPost[e.id] or T.allow[e.id])
end

local Judge
local function JudgeCall(e)
    local bad = db.treasurer.bad[e.id]
    if (bad and (bad.n or 0) >= 2) or KnownBuggy(e) then
        e.call, e.ahTotal, e.vendorTotal, e.ah = "buggy", 0, e.sell * e.count, nil
        e.why = (bad and (bad.n or 0) >= 2)
            and ("posting this froze the auction house %d time%s - UglyUI won't post it"):format(bad.n, bad.n == 1 and "" or "s")
            or "some \"Scroll: ...\" items freeze the auction house when posted - this one hasn't posted fine yet. Vendor it, or Shift-click to try anyway"
        return
    end
    local p = not ns.AHRough(e.id) and ns.AHPrice(e.id) or nil
    e.ah = p
    e.vendorTotal = e.sell * e.count
    local tr = db.treasurer.tries[e.id]
    if not p then
        e.ahTotal = 0
        local empty = db.treasurer.empty[e.id]
        local scanned = empty and (Now() - empty) < STALE
        if tr and tr.sold then
            -- nobody else lists it, but ours sold before at this price: use it
            e.post, e.call, e.why = tr.sold, "try", "sold before"
        elseif scanned and db.treasurer.tryEmpty and e.sell > 0 then
            local n = tr and tr.n or 0
            if n >= #TRY_STEPS then e.call = "vendor" e.why = "didn't sell 3 times" return end
            local mult = math.max(1.2, (db.treasurer.tryMult or 3) * TRY_STEPS[n + 1])
            e.post, e.call = math.floor(e.sell * mult), "try"
            e.why = ("nobody's selling - trying %.1fx vendor"):format(mult)
        else
            e.call = scanned and "none" or "unscanned"
            return
        end
        e.ahTotal = e.post * e.count * AH_CUT
        return
    end
    local unit = math.max(1, p - (db.treasurer.undercut or 1))
    e.post = unit
    e.ahTotal = unit * e.count * AH_CUT
    local bar = e.vendorTotal * (1 + (db.treasurer.minGain or 20) / 100) + 10
    e.call = (e.ahTotal > bar) and "auction" or "vendor"
end

-- remember the call as a letter for the bag window (A auction, V vendor, T try); a fresh "nobody lists it,
-- not trying" clears it, an item not scanned yet keeps whatever it had
-- Tags last a day: then the letter comes off the bag item and the list says "scan again". Vendor and keep picks of your
-- own stay; auction and try picks are remembered, and count again after the next scan.
function ns.TreasurerOld(id)
    local T = db.treasurer
    local mine = T.calls and T.calls[id]
    if mine == "vendor" or mine == "keep" then return false end
    local seen = math.max(T.prices[id] and T.prices[id].t or 0, T.empty[id] or 0)
    return seen > 0 and Now() - seen > 24 * 3600
end
-- what you picked for an item beats the scan. Auction needs a price from a scan; try asks above vendor price.
function ns.TreasurerPrice(e, call)
    local p, tr = not ns.AHRough(e.id) and ns.AHPrice(e.id) or nil, db.treasurer.tries[e.id]
    local under = p and math.max(1, p - (db.treasurer.undercut or 1))
    if call == "auction" then return under end
    if under and under > e.sell then return under end
    if tr and tr.sold then return tr.sold end
    if e.sell > 0 then
        return math.floor(e.sell * math.max(1.2, (db.treasurer.tryMult or 3) * TRY_STEPS[math.min(#TRY_STEPS, (tr and tr.n or 0) + 1)]))
    end
    return under
end
local function YourCall(e)
    local want = db.treasurer.calls and db.treasurer.calls[e.id]
    e.mine = nil
    if not want or e.call == "buggy" then return end
    if want == "keep" or want == "vendor" then
        e.call, e.ahTotal = want, e.ahTotal or 0   -- its auction price stays in the tooltip
    else
        local unit = ns.TreasurerPrice(e, want)
        if not unit then return end   -- no price to go on yet: scan it first
        e.call, e.post = want, unit
        e.ahTotal = unit * e.count * AH_CUT
    end
    e.why, e.mine = "you picked this", true
end
local MARK = { auction = "A", vendor = "V", buggy = "V", try = "T" }
Judge = function(e, anyAge)   -- anyAge: old prices are good enough, and no letters (the bank alt's mail)
    JudgeCall(e)
    YourCall(e)
    if anyAge then return end
    e.old = e.call ~= "buggy" and ns.TreasurerOld(e.id) or nil
    if e.old then
        e.call, e.why = "unscanned", "its last scan was more than a day ago"
        if db.treasurer.marks then db.treasurer.marks[e.id] = nil end
        return
    end
    local T = db.treasurer
    T.marks = T.marks or {}
    local m = MARK[e.call]
    if m then T.marks[e.id] = m elseif e.call == "none" or e.call == "keep" then T.marks[e.id] = nil end
end
-- forget the letter (and the vendor-list checkbox) of anything that's no longer in your bags.
-- Reads item IDs straight from the slots, and does nothing if the bags read as empty (not loaded yet at login).
local function PruneMarks()
    local T = db.treasurer
    if not (T.marks and next(T.marks)) and not (T.vendorKeep and next(T.vendorKeep)) then return end
    local have, any = {}, false
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id = SlotInfo(bag, slot)
            if id then have[id], any = true, true end
        end
    end
    if not any then return end
    for id in pairs(T.marks or {}) do if not have[id] or ns.TreasurerOld(id) then T.marks[id] = nil end end
    for id in pairs(T.vendorKeep or {}) do if not have[id] then T.vendorKeep[id] = nil end end
end
ns.TreasurerPruneMarks = PruneMarks

function ns.TreasurerMark(id)
    if not (db and db.treasurer.enabled and db.treasurer.bagMarks ~= false and id) then return end
    return db.treasurer.marks and not ns.IsTool(id) and not ns.TreasurerOld(id) and db.treasurer.marks[id] or nil
end

---------------------------------------------------------------------------
-- Auction house: old (QueryAuctionItems) or new (C_AuctionHouse)
---------------------------------------------------------------------------
local AH = {}
local function Modern() return C_AuctionHouse and C_AuctionHouse.SendSearchQuery and true or false end

local scan = { queue = {}, i = 0, running = false, waiting = nil, started = 0, found = 0 }
local Status, RefreshPanel   -- below
local barg, StartBargains, ShowBargain   -- bargain finder, further down
local outl, StartOutliers, OutlierResults, PauseOutliers, OutlierRows   -- outlier finder, further down
local writ, StartWrits, WritResults, PauseWrits, WritRows   -- writ scanner, further down

local function ScanNext()
    if not scan.running then return end
    scan.i = scan.i + 1
    local e = scan.queue[scan.i]
    if not e then
        scan.running = false
        Status((scan.mats and "Craft prices done: %d of %d are for sale. Item tooltips show what things cost to craft."
            or "Scan done: prices for %d of %d items."):format(scan.found, #scan.queue))
        RefreshPanel()
        if ns.BagsRefresh then C_Timer.After(0.2, function() pcall(ns.BagsRefresh) end) end   -- A / V / T letters
        return
    end
    Status(("Scanning %d / %d: %s"):format(scan.i, #scan.queue, e.name))
    scan.waiting, scan.sent = e, GetTime()
    AH.Query(e)
end

-- unit = cheapest price, or nil when the AH answered "none listed".
-- timedOut = the AH never answered: that tells us nothing, so it's not counted as "none listed".
local function Got(e, unit, timedOut)
    if scan.waiting ~= e then return end
    scan.waiting = nil
    if timedOut then
        scan.misses = (scan.misses or 0) + 1
        if scan.misses >= 4 then
            scan.running = false
            Status("The auction house stopped answering searches. Wait a minute and scan again (what you got so far is saved).")
            RefreshPanel()
            return
        end
        -- try the same item again after a short breather
        scan.i = scan.i - 1
        C_Timer.After(2, function() ns.Guard("Treasurer", ScanNext) end)
        return
    end
    scan.misses = 0
    if unit then
        Remember(e.id, unit) scan.found = scan.found + 1
        db.treasurer.empty[e.id] = nil
    else
        db.treasurer.empty[e.id] = Now()
    end
    C_Timer.After(1.5, function() ns.Guard("Treasurer", ScanNext) end)   -- unhurried: searches count toward the AH limit
end

-- old auction house
local legacyWait = 0
function AH.LegacyQuery(e)
    local function send()
        if not scan.running or scan.waiting ~= e then return end
        if CanSendAuctionQuery and not CanSendAuctionQuery() then
            legacyWait = legacyWait + 1
            if legacyWait > 60 then legacyWait = 0 Got(e, nil, true) return end
            C_Timer.After(0.1, send)
            return
        end
        legacyWait = 0
        -- name, minLevel, maxLevel, page, usable, rarity, getAll, exactMatch
        local ok = pcall(QueryAuctionItems, e.name, nil, nil, 0, false, nil, false, true)
        if not ok then pcall(QueryAuctionItems, e.name, nil, nil, 0, nil, nil, false, true) end
    end
    send()
end
function AH.LegacyResults()
    local e = scan.waiting
    if not e then return end
    local best
    for i = 1, (GetNumAuctionItems and GetNumAuctionItems("list") or 0) do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
        if itemID == e.id and buyout and buyout > 0 and (count or 0) > 0 then
            local unit = buyout / count
            if not best or unit < best then best = unit end
        end
    end
    Got(e, best and math.floor(best) or nil)
end

-- new auction house
local readyWait = 0
function AH.ModernQuery(e)
    -- the new AH rate-limits requests; wait until it's ready instead of having the search dropped
    if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
        readyWait = readyWait + 1
        if readyWait < 30 then
            C_Timer.After(0.1, function()
                if scan.running and scan.waiting == e then scan.sent = GetTime() ns.Guard("Treasurer", AH.ModernQuery, e) end
            end)
            return
        end
    end
    readyWait = 0
    local key = C_AuctionHouse.MakeItemKey and C_AuctionHouse.MakeItemKey(e.id)
    if not key then Got(e, nil, true) return end
    local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
    local ok = pcall(C_AuctionHouse.SendSearchQuery, key, sorts, false)
    if not ok then Got(e, nil, true) end
end
function AH.ModernResults(event, arg)
    local e = scan.waiting
    if not e then return end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg ~= e.id then return end
    -- gear: the answer carries its item key; a late answer for the item before must not count for this one
    if event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg) == "table" and arg.itemID and arg.itemID ~= e.id then return end
    -- the cheapest buyout of everything that came back: don't trust result #1 to be the cheapest
    -- (gear searches aren't always sorted by price, and bid-only listings have no buyout at all)
    local unit
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        local n = C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(e.id) or 1
        for i = 1, math.min(math.max(1, n or 1), 50) do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo and C_AuctionHouse.GetCommoditySearchResultInfo(e.id, i)
            local u = r and r.unitPrice
            if u and u > 0 and (not unit or u < unit) then unit = u end
        end
    else
        local key = C_AuctionHouse.MakeItemKey(e.id)
        local n = C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetNumItemSearchResults(key) or 1
        for i = 1, math.min(math.max(1, n or 1), 100) do
            local r = C_AuctionHouse.GetItemSearchResultInfo and C_AuctionHouse.GetItemSearchResultInfo(key, i)
            if r then
                local qty = math.max(1, r.quantity or 1)
                local u = r.buyoutAmount and (r.buyoutAmount / qty)
                if u and u > 0 and (not unit or u < unit) then unit = math.floor(u) end
            end
        end
        if not unit then   -- only bids listed: the lowest bid is the best guess we have
            local r = C_AuctionHouse.GetItemSearchResultInfo and C_AuctionHouse.GetItemSearchResultInfo(key, 1)
            unit = r and r.bidAmount
        end
        if ns.DebugNote then ns.DebugNote(("Treasurer price: %s (%d) %d listing%s, cheapest %s"):format(e.name, e.id, n or 0,
            n == 1 and "" or "s", unit and Money(unit) or "none")) end
    end
    Got(e, unit)
end

function AH.Query(e) if Modern() then AH.ModernQuery(e) else AH.LegacyQuery(e) end end

-- a search that never answers (nothing listed, or the server ignored it) moves on after a few seconds
local watchdog = CreateFrame("Frame")
watchdog:SetScript("OnUpdate", function()
    if scan.running and scan.waiting and GetTime() - (scan.sent or 0) > 5 then Got(scan.waiting, nil, true) end
end)

local function StartScan()
    if scan.running then scan.running = false Status("Scan stopped.") return end
    -- only search what we don't have a recent price for (Shift-click Scan to redo everything):
    -- every search counts toward the auction house's "too fast" limit
    local fresh = IsShiftKeyDown()
    scan.queue = {}
    for _, e in ipairs(SellableItems()) do
        local pr = db.treasurer.prices[e.id]
        local em = db.treasurer.empty[e.id]
        local seen = math.max(pr and not ns.AHRough(e.id) and pr.t or 0, em or 0)
        if fresh or seen == 0 or Now() - seen > 6 * 3600 then scan.queue[#scan.queue + 1] = e end
    end
    table.sort(scan.queue, function(a, b) return a.name < b.name end)
    scan.i, scan.found, scan.running, scan.misses, scan.mats = 0, 0, true, 0, false
    if #scan.queue == 0 then scan.running = false Status("All prices are from the last 6 hours - nothing to search. (Shift-click to scan anyway.)") return end
    ScanNext()
end

---------------------------------------------------------------------------
-- Posting (one auction per click)
---------------------------------------------------------------------------
local posted = {}       -- itemID -> true once every stack of it has been posted this visit
local postedSlot = {}   -- "bag:slot" -> time posted (the bag takes a moment to update)

local function FreshStack(e)
    for _, s in ipairs(e.stacks) do
        local k = s.bag .. ":" .. s.slot
        if not s.locked and not (postedSlot[k] and GetTime() - postedSlot[k] < 5) then return s end
    end
end

-- A post only counts once the auction house says "auction created". Until then it's waiting; if the AH
-- refuses (busy, an error) or says nothing for a few seconds, we tell you and nothing is marked posted.
local waitPost   -- { e, st, unit, qty, t }
local busySince  -- when the AH first said "busy" to a post click

-- Posting pace. The auction house allows a short burst of posts, then says "posting too fast" and stops
-- answering anything (posts, searches, your auctions) for a long while. So: a gap between posts, and a
-- one-minute back-off whenever it complains.
local nextPostAt = 0
local gapTotal = 10   -- length of the current countdown, for the bar
local function PostWait() return math.max(0, nextPostAt - GetTime()) end
local function BackOff(seconds, why)
    if GetTime() + seconds > nextPostAt then gapTotal = seconds end
    nextPostAt = math.max(nextPostAt, GetTime() + seconds)
    if ns.DebugNote then ns.DebugNote(("Treasurer: backing off %ds (%s)"):format(seconds, tostring(why))) end
end
ns.TreasurerBackOff = BackOff

local function StartGap()
    gapTotal = db.treasurer.postGap or 10
    nextPostAt = math.max(nextPostAt, GetTime() + gapTotal)
end
local hookedPosts = false
local function HookPosts()
    if hookedPosts then return end
    hookedPosts = true
    if C_AuctionHouse then
        for _, fn in ipairs({ "PostCommodity", "PostItem" }) do
            if C_AuctionHouse[fn] then hooksecurefunc(C_AuctionHouse, fn, function() StartGap() end) end
        end
    end
    if type(PostAuction) == "function" then hooksecurefunc("PostAuction", function() StartGap() end) end
end

local function PostConfirmed(why)
    local w = waitPost
    if not w then return end
    waitPost = nil
    local e, st = w.e, w.st
    db.treasurer.bad[e.id] = nil
    db.treasurer.okPost[e.id] = true   -- posted fine: never held back as a "might freeze" scroll
    if PostWait() <= 0 then StartGap() end   -- in case the post didn't go through the hooked functions
    if ns.DebugNote then ns.DebugNote(("Treasurer: %s confirmed by %s (%s AH)"):format(e.name, tostring(why), Modern() and "new" or "old")) end
    -- double-check a moment later that it really left your bags
    C_Timer.After(2.5, function()
        local id, count = SlotInfo(st.bag, st.slot)
        if id == e.id and count == st.count then
            local pend = db.treasurer.pending[e.name]
            if pend and #pend > 0 then table.remove(pend) end
            posted[e.id] = nil
            postedSlot[st.bag .. ":" .. st.slot] = nil
            ns.P(("|cffff5555%s is still in your bags|r - the auction house said ok but didn't take it. Turn on /ugly debug, "
                .. "try once more, then /ugly log save."):format(e.name))
            if ns.DebugNote then ns.DebugNote("Treasurer: " .. e.name .. " still in bags after " .. tostring(why)) end
            ns.Guard("Treasurer", RefreshPanel)
        end
    end)
    postedSlot[st.bag .. ":" .. st.slot] = GetTime()
    -- remember it, so the "sold" / "expired" mail can tell us how it went
    local pend = db.treasurer.pending[e.name] or {}
    pend[#pend + 1] = { id = e.id, unit = w.unit, t = Now() }
    db.treasurer.pending[e.name] = pend
    if not FreshStack(e) or w.all then posted[e.id] = true end
    ns.P(("posted %s x%d at %s each."):format(e.link or e.name, w.qty, Money(w.unit)))
    Status("Posted " .. e.name .. ".")
    if ns.BankPosted then ns.BankPosted(w.unit * w.qty * AH_CUT) end
    C_Timer.After(0.6, function() ns.Guard("Treasurer", RefreshPanel) end)
end

local Confirm   -- below
local function ReleaseSell()
    -- a post the AH is still holding (e.g. waiting for "are you sure?") keeps it busy until it's let go
    if C_AuctionHouse and C_AuctionHouse.CancelSell then pcall(C_AuctionHouse.CancelSell) end
end

local function PostFailed(reason, noBlame)
    local w = waitPost
    if not w then return end
    waitPost = nil
    if Confirm then Confirm:Hide() end
    if not w.assisted then ReleaseSell() end
    -- the AH going quiet right after this item: count it; twice and it's treated as an AH bug
    local b = db.treasurer.bad[w.e.id] or { n = 0 }
    if not noBlame then b.n = (b.n or 0) + 1 end
    db.treasurer.bad[w.e.id] = b
    if b.n >= 2 then ns.P(("|cffff5555%s keeps freezing the auction house|r - UglyUI won't post it anymore (Shift-click its row to allow it again)."):format(w.e.name)) end
    local msg = ("%s didn't post%s - click again."):format(w.e.name, reason and (": " .. reason) or "")
    ns.P(msg)
    Status(msg)
    ns.LogError("Treasurer", "post failed: " .. w.e.name .. " " .. tostring(reason))
    RefreshPanel()
end

-- New AH, "Sell tab" way: load the item into Blizzard's own Sell tab with our price filled in, and you
-- press Blizzard's Post button. The game then does every step it normally does before a post, which
-- direct posting from an addon skips (on Forever, direct posts stop going through after the first one).
local function SellFrame()
    local f = AuctionHouseFrame
    if not f then return end
    for _, k in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local sf = f[k]
        if sf and sf:IsShown() then return sf end
    end
end

local function FillPrice(unit)
    local sf = SellFrame()
    local input = sf and sf.PriceInput
    if input and input.SetAmount then pcall(input.SetAmount, input, unit) return true end
    if input and input.MoneyInputFrame and MoneyInputFrame_SetCopper then pcall(MoneyInputFrame_SetCopper, input.MoneyInputFrame, unit) return true end
end

local function PostViaSellTab(e, st, unit)
    if ns.TreasurerTabHide then ns.TreasurerTabHide() end
    local loc = ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(st.bag, st.slot)
    if not (loc and AuctionHouseFrame and AuctionHouseFrame.SetPostItem) then return false end
    local ok = pcall(AuctionHouseFrame.SetPostItem, AuctionHouseFrame, loc)
    if not ok then return false end
    -- Blizzard fills in its own price when its price lookup comes back; put ours back over it a few times
    for _, delay in ipairs({ 0.2, 0.8, 1.6 }) do
        C_Timer.After(delay, function() FillPrice(unit) end)
    end
    waitPost = { e = e, st = st, unit = unit, qty = e.count, t = GetTime(), all = true, assisted = true }
    Status(("|cff33ff33%s is ready in the Sell tab at %s each - press the Post button there.|r"):format(e.name, Money(unit)))
    ns.P(("%s is loaded in the Sell tab at %s each - press Post there."):format(e.link or e.name, Money(unit)))
    local mine = waitPost
    C_Timer.After(90, function() if waitPost == mine then waitPost = nil end end)
    return true
end

-- a price for posting something the Treasurer wouldn't pick itself (you clicked its row)
local function ForcePrice(e)
    if e.post then return e.post end
    local p = not ns.AHRough(e.id) and ns.AHPrice(e.id) or nil
    if p then return math.max(1, p - (db.treasurer.undercut or 1)) end
    return math.max(1, math.floor((e.sell or 0) * (db.treasurer.tryMult or 3)))
end

local function PostOne(e, forced)
    if not e or e.call == "buggy" then return end
    if e.call == "keep" then ns.P(e.name .. " is set to keep. Right-click it to change that.") return end
    if forced and not (e.call == "auction" or e.call == "try") then
        e.post = ForcePrice(e)
    elseif e.call ~= "auction" and e.call ~= "try" then
        return
    end
    if not e.post then return end
    if InCombatLockdown() then return end
    if scan.running then ns.P("stop or finish the scan first - the auction house ignores posts while it's searching.") return end
    if PostWait() > 0 then
        ns.P(("waiting %ds before the next post so the auction house doesn't lock you out."):format(math.ceil(PostWait())))
        return
    end
    if waitPost then
        if not waitPost.assisted and GetTime() - waitPost.t < 4 then ns.P("still waiting for the last post to go through.") return end
        waitPost = nil
    end
    local st = FreshStack(e)
    if not st then return end
    local dur = db.treasurer.duration or 2
    local unit = e.post
    if Modern() and db.treasurer.sellTab ~= false then
        if PostViaSellTab(e, st, unit) then return end
        ns.P("couldn't load it into the Sell tab - trying to post directly instead.")
    end
    if Modern() then
        -- The AH limits how fast you can post. When it says busy, wait - pushing posts at it only drops them
        -- (and may keep the limit on longer). The button comes back by itself when the AH says it's ready.
        if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
            busySince = busySince or GetTime()
            ns.P("the auction house is busy - the button comes back when it's ready.")
            RefreshPanel()
            return
        end
        busySince = nil
        local loc = ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(st.bag, st.slot)
        if not loc then return end
        local isCommodity = C_AuctionHouse.GetItemCommodityStatus
            and C_AuctionHouse.GetItemCommodityStatus(loc) == (Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity or 2)
        waitPost = { e = e, st = st, unit = unit, qty = isCommodity and e.count or st.count, t = GetTime(), all = isCommodity,
                     loc = loc, dur = dur, commodity = isCommodity }
        local ok, err
        if isCommodity then
            ok, err = pcall(C_AuctionHouse.PostCommodity, loc, dur, e.count, unit)
        else
            ok, err = pcall(C_AuctionHouse.PostItem, loc, dur, st.count, nil, unit * st.count)
        end
        if not ok then PostFailed(tostring(err)) return end
    else
        if CursorHasItem() then ClearCursor() end
        local pickup = (CT and CT.PickupContainerItem) or PickupContainerItem
        pickup(st.bag, st.slot)
        if ClickAuctionSellItemButton then ClickAuctionSellItemButton() end
        ClearCursor()
        -- old AH takes the price per stack
        local buyout = unit * st.count
        local bid = math.max(1, math.floor(buyout * 0.95))
        waitPost = { e = e, st = st, unit = unit, qty = st.count, t = GetTime() }
        local ok, err = pcall(PostAuction, bid, buyout, dur, st.count, 1)
        if not ok then PostFailed(tostring(err)) return end
    end
    Status(("Posting %s..."):format(e.name))
    local mine = waitPost
    C_Timer.After(4, function()
        if mine and waitPost == mine and not mine.warned then ns.Guard("Treasurer", PostFailed, "the auction house never answered") end
    end)
end

---------------------------------------------------------------------------
-- Panel next to the auction house
---------------------------------------------------------------------------
local P = CreateFrame("Frame", "UglyUITreasurer", UIParent)
P:SetSize(330, 420)
P:SetFrameStrata("HIGH")
P:EnableMouse(true)
P:Hide()
P.edge = P:CreateTexture(nil, "BACKGROUND", nil, -2)
P.edge:SetAllPoints()
P.bg = P:CreateTexture(nil, "BACKGROUND", nil, -1)
P.bg:SetPoint("TOPLEFT", 2, -2)
P.bg:SetPoint("BOTTOMRIGHT", -2, 2)
P.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
P.title = P:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
P.title:SetPoint("TOPLEFT", 10, -9)
P.title:SetText("Treasurer")

local function SmallBtn(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local scanBtn = SmallBtn(P, 100, 24, "Scan my bags", function()
    if P.mode == "bargains" or P.mode == "crates" or P.mode == "outliers" or P.mode == "writs" then P.mode = "bags" RefreshPanel() return end   -- first click: back to your bag list
    StartScan() RefreshPanel()
end,
    "Looks up prices for what's in your bags that hasn't been priced in the last 6 hours (Shift-click: everything). "
    .. "It goes slowly on purpose - the auction house locks you out if you search or post too fast. Click again to stop.")
scanBtn:SetPoint("TOPLEFT", 10, -34)
local DUR = { "12h", "24h", "48h" }
local BARGAIN_STEPS = { 5, 25, 50, 100, 500 }   -- copper per item: the bargain threshold choices
local durBtn = SmallBtn(P, 44, 24, "24h", function()
    if P.mode == "writs" then P.WritView() return end
    if P.mode == "crates" then
        db.treasurer.cratesAll = not db.treasurer.cratesAll
        if crate and crate.done and db.treasurer.cratesAll then ns.P("crates of every level: Shift-click Favor crates to price their bundles too.") end
    elseif P.mode == "outliers" then
        local steps, cur, idx = P.OutlierSteps, db.treasurer.outlierMin or 5000, 1
        for i, v in ipairs(steps) do if v == cur then idx = i end end
        local dir = IsShiftKeyDown() and -1 or 1
        db.treasurer.outlierMin = steps[(idx - 1 + dir) % #steps + 1]
    elseif P.mode == "bargains" then
        local cur, idx = db.treasurer.bargainMin or 50, 1
        for i, v in ipairs(BARGAIN_STEPS) do if v == cur then idx = i end end
        local dir = IsShiftKeyDown() and -1 or 1
        db.treasurer.bargainMin = BARGAIN_STEPS[(idx - 1 + dir) % #BARGAIN_STEPS + 1]
    else
        db.treasurer.duration = (db.treasurer.duration or 2) % 3 + 1
    end
    RefreshPanel()
end, nil)
durBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if P.mode == "writs" then
        GameTooltip:AddLine("Zones or writs", 1, 0.82, 0)
        GameTooltip:AddLine("Switch between the zone list (pick zones, compare them) and the writs of the picked zones, cheapest first.", 1, 1, 1, true)
    elseif P.mode == "crates" then
        GameTooltip:AddLine("Which crates", 1, 0.82, 0)
        GameTooltip:AddLine("Mine = only crates you can open at your level. All = every level (e.g. to stock up before you level).", 1, 1, 1, true)
    elseif P.mode == "outliers" then
        GameTooltip:AddLine("Smallest flip profit to show", 1, 0.82, 0)
        GameTooltip:AddLine("Only outliers that make at least this much if you buy them and relist. Click: higher (10s, 50s, 1g, 5g, 20g). Shift-click: lower.", 1, 1, 1, true)
    elseif P.mode == "bargains" then
        GameTooltip:AddLine("Smallest profit to show", 1, 0.82, 0)
        GameTooltip:AddLine("Only bargains that make at least this much per item. Click: higher (5c, 25c, 50c, 1s, 5s). Shift-click: lower.", 1, 1, 1, true)
    else
        GameTooltip:AddLine("How long your auctions run. Longer costs a bigger deposit (you get it back when it sells).", 1, 1, 1, true)
    end
    GameTooltip:Show()
end)
durBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
durBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
local bargBtn = SmallBtn(P, 154, 24, "Vendor trash bargains", function()
    if P.mode == "bargains" and not barg.running and barg.done and not IsShiftKeyDown() then P.mode = "bags" RefreshPanel() return end
    StartBargains()
end, "Vendor trash bargains: auctions selling for less than a vendor pays - buy them, then sell them to a vendor. Goes through the whole "
    .. "auction house one item type at a time, slowly so you don't get locked out. Click to stop, click again to continue. "
    .. "Shift-click: start over. 'Scan my bags' takes you back to your bag list.")
bargBtn:SetPoint("LEFT", durBtn, "RIGHT", 6, 0)
-- "are you sure about this price?" from the auction house: answer it instead of leaving it hanging
Confirm = CreateFrame("Frame", nil, P)
Confirm:SetSize(310, 50)
Confirm:SetFrameLevel(P:GetFrameLevel() + 20)
Confirm.bg = Confirm:CreateTexture(nil, "BACKGROUND")
Confirm.bg:SetAllPoints()
Confirm.bg:SetColorTexture(0.25, 0.12, 0.02, 0.97)
Confirm.text = Confirm:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
Confirm.text:SetPoint("TOPLEFT", 6, -5)
Confirm.text:SetPoint("RIGHT", -6, 0)
Confirm.text:SetJustifyH("LEFT")
Confirm:Hide()
P.status = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
P.status:SetPoint("TOPLEFT", scanBtn, "BOTTOMLEFT", 0, -6)
P.status:SetPoint("RIGHT", -10, 0)
P.status:SetJustifyH("LEFT")
Status = function(text) P.status:SetText(text or "") end

local yesBtn = SmallBtn(Confirm, 100, 20, "Post it", function()
    local w = waitPost
    if not (w and w.warned) then Confirm:Hide() return end
    local ok, err
    if w.commodity and C_AuctionHouse.ConfirmPostCommodity then
        ok, err = pcall(C_AuctionHouse.ConfirmPostCommodity, w.loc, w.dur, w.qty, w.unit)
    elseif C_AuctionHouse.ConfirmPostItem then
        ok, err = pcall(C_AuctionHouse.ConfirmPostItem, w.loc, w.dur, w.qty, nil, w.unit * w.qty)
    end
    Confirm:Hide()
    if not ok then PostFailed("couldn't confirm: " .. tostring(err), true) return end
    w.warned, w.t = false, GetTime()
    Status("Confirmed - posting...")
end, "Post it at this price anyway.")
yesBtn:SetPoint("BOTTOMLEFT", 6, 5)
local noBtn = SmallBtn(Confirm, 100, 20, "Cancel", function() PostFailed("cancelled", true) end, "Don't post it. (Lets the auction house go.)")
noBtn:SetPoint("LEFT", yesBtn, "RIGHT", 6, 0)

local postBtn = SmallBtn(P, 310, 26, "Post next", nil, nil)
postBtn:SetPoint("BOTTOMLEFT", 10, 34)
-- countdown bar above the post button (fills back up as the wait runs out)
local cd = CreateFrame("StatusBar", nil, P)
cd:SetSize(310, 8)
cd:SetPoint("BOTTOMLEFT", postBtn, "TOPLEFT", 0, 4)
cd:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
cd:SetMinMaxValues(0, 1)
cd.bg = cd:CreateTexture(nil, "BACKGROUND")
cd.bg:SetAllPoints()
cd.bg:SetColorTexture(0, 0, 0, 0.6)
cd:Hide()
local wasWaiting = false
P.total = P:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
P.total:SetPoint("BOTTOMLEFT", 10, 12)
P.total:SetPoint("RIGHT", -10, 0)
P.total:SetJustifyH("LEFT")

local CALL = { auction = "|cff33ff33AUCTION|r", vendor = "|cffffd200vendor|r", none = "|cff888888none listed|r",
               try = "|cff66ccffTRY|r", unscanned = "|cff888888not scanned|r", buggy = "|cffff5555BUGGED|r", keep = "|cffbb99ffkeep|r" }
local rows = {}
local function Row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, P)
    r:SetHeight(20)
    r:SetPoint("TOPLEFT", 10, (P.rowTop or -78) - (i - 1) * 21)
    r:SetPoint("RIGHT", -10, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetWidth(120)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.val:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.val:SetWidth(125)
    r.val:SetJustifyH("RIGHT")
    r.call = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.call:SetPoint("RIGHT")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r:SetScript("OnEnter", function(self)
        if self.wzone and P.WritZoneTip then P.WritZoneTip(self, self.wzone) return end
        if self.writ and P.WritTip then P.WritTip(self, self.writ) return end
        if self.crate and P.CrateTip then P.CrateTip(self, self.crate) return end
        if self.outlier and P.OutlierTip then P.OutlierTip(self, self.outlier) return end
        local b = self.bargain
        if b then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if b.link then pcall(GameTooltip.SetHyperlink, GameTooltip, b.link) else GameTooltip:AddLine(b.name) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Cheapest on the AH", Money(b.price) .. " each", 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine("Vendor pays", Money(b.sell) .. " each", 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine("Profit", Money(b.profit) .. " each", 0.2, 1, 0.2, 0.2, 1, 0.2)
            GameTooltip:AddLine((" %d on the auction house in total - only the cheapest are below vendor price."):format(b.qty or 1), 1, 1, 1, true)
            GameTooltip:AddLine(("Click to open them in the Buy tab (cheapest first). Buy every one priced at %s or less, stop when the price goes higher."):format(
                Money(b.sell - 1)), 0.7, 0.7, 0.7, true)
            GameTooltip:Show()
            return
        end
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) else GameTooltip:AddLine(e.name) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("You have", e.count, 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine("Vendor (all)", Money(e.vendorTotal), 1, 1, 1, 1, 1, 1)
        if e.ah then
            GameTooltip:AddDoubleLine("Auction (all, after the cut)", Money(e.ahTotal), 1, 1, 1, 1, 1, 1)
            GameTooltip:AddDoubleLine("Would post at", Money(e.post) .. " each", 1, 1, 1, 1, 1, 1)
        end
        if e.mine then
            if e.call == "try" or (e.call == "auction" and not e.ah) then GameTooltip:AddDoubleLine("Would post at", Money(e.post) .. " each", 1, 1, 1, 1, 1, 1) end
            if e.old then GameTooltip:AddLine(e.why, 1, 0.7, 0.28) end
            GameTooltip:AddLine("You picked this. Right-click to change it.", 0.73, 0.6, 1)
        elseif e.call == "try" then
            GameTooltip:AddDoubleLine("Would post at", Money(e.post) .. " each", 1, 1, 1, 1, 1, 1)
            GameTooltip:AddLine("Nobody else is selling this (" .. (e.why or "") .. "). If it comes back unsold it tries "
                .. "cheaper next time, and after 3 misses it says vendor it.", 0.4, 0.8, 1, true)
        elseif e.call == "buggy" then
            GameTooltip:AddLine(e.why, 1, 0.4, 0.4, true)
            GameTooltip:AddLine("Shift-click to allow posting it again.", 0.7, 0.7, 0.7)
        elseif e.why then
            GameTooltip:AddLine(e.why, 0.7, 0.7, 0.7)
        end
        local tr = db.treasurer.tries[e.id]
        if tr and tr.sold then GameTooltip:AddDoubleLine("Yours sold for", Money(tr.sold) .. " each", 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
        if e.call == "auction" or e.call == "try" then
            GameTooltip:AddLine("Click to post it now.", 0.2, 1, 0.2)
        elseif e.call ~= "buggy" and e.call ~= "keep" then
            GameTooltip:AddLine(("Click to post it anyway at %s each."):format(Money(ForcePrice(e))), 1, 0.82, 0)
        end
        if not e.mine then GameTooltip:AddLine("Right-click for auction, try, vendor or keep.", 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if self.e and not (self.wzone or self.writ or self.crate or self.outlier or self.bargain) then P.ItemMenu(self, self.e) end
            return
        end
        if self.wzone and P.WritZoneClick then P.WritZoneClick(self.wzone, IsShiftKeyDown()) return end
        if self.writ and P.WritClick then P.WritClick(self.writ, IsShiftKeyDown()) return end
        if self.crate and P.CrateClick then P.CrateClick(self.crate, IsShiftKeyDown()) return end
        if self.outlier and P.OutlierClick then P.OutlierClick(self.outlier) return end
        if self.bargain then ShowBargain(self.bargain) return end
        local e = self.e
        if e and IsShiftKeyDown() and e.call == "buggy" then
            db.treasurer.bad[e.id] = nil
            db.treasurer.allow[e.id] = true
            ns.P(e.name .. " can be posted again.")
            RefreshPanel()
            return
        end
        PostOne(e, true)   -- clicking a row posts it, whatever the call says
    end)
    rows[i] = r
    return r
end

---------------------------------------------------------------------------
-- Right-click an item in your bag list: say what to do with it. It's remembered for that item until you change it.
---------------------------------------------------------------------------
do
    local menu
    local function Pick(e, call)
        local T = db.treasurer
        T.calls = T.calls or {}
        T.calls[e.id] = call
        if T.marks then T.marks[e.id] = nil end
        if call == "vendor" and T.vendorKeep then T.vendorKeep[e.id] = nil end   -- ticked again in the vendor list
        Judge(e)
        menu:Hide()
        RefreshPanel()
        if ns.BagsRefresh then pcall(ns.BagsRefresh) end
    end
    local function Build()
        menu = CreateFrame("Frame", "UglyUITreasurerMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu.edge = menu:CreateTexture(nil, "BACKGROUND", nil, -2)
        menu.edge:SetAllPoints()
        menu.bg = menu:CreateTexture(nil, "BACKGROUND", nil, -1)
        menu.bg:SetPoint("TOPLEFT", 1, -1)
        menu.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        menu.bg:SetColorTexture(0.03, 0.03, 0.05, 0.98)
        menu.title = menu:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        menu.title:SetPoint("TOPLEFT", 9, -8)
        menu.title:SetWidth(262)
        menu.title:SetJustifyH("LEFT")
        menu.title:SetWordWrap(false)
        menu.items = {}
        menu:SetScript("OnUpdate", function(self)   -- a click anywhere else closes it
            if not P:IsVisible() or (IsMouseButtonDown and IsMouseButtonDown() and not self:IsMouseOver()) then self:Hide() end
        end)
        menu:Hide()
    end
    function P.ItemMenu(row, e)
        if not menu then Build() end
        if menu:IsShown() and menu.id == e.id then menu:Hide() return end
        menu.id = e.id
        GameTooltip:Hide()
        local r, g, b = ns.BorderRGB()
        menu.edge:SetColorTexture(r, g, b, 1)
        menu.title:SetText(e.name)
        local now = db.treasurer.calls and db.treasurer.calls[e.id]
        local function Each(call)
            local u = ns.TreasurerPrice(e, call)
            return u and Money(u) .. " each" .. (u <= e.sell and " |cffff9933(under vendor)|r" or "")
        end
        local nope = db.treasurer.empty[e.id] and "|cff888888nobody's selling|r" or "|cff888888scan it first|r"
        local auto = { id = e.id, name = e.name, count = e.count, sell = e.sell }
        JudgeCall(auto)
        local list = {
            { nil, "Let Treasurer decide", (ns.TreasurerOld(e.id) and "|cffffb347scan again|r" or CALL[auto.call] or "") },
            { "auction", "Auction it", Each("auction") or nope, Each("auction") == nil },
            { "try", "Try it above vendor price", Each("try") or nope, Each("try") == nil },
            { "vendor", "Vendor it", e.sell > 0 and Money(e.sell) .. " each" or "|cff888888no vendor price|r", e.sell <= 0 },
            { "keep", "Keep it, never sell" },
        }
        for i, o in ipairs(list) do
            local it = menu.items[i]
            if not it then
                it = CreateFrame("Button", nil, menu)
                it:SetSize(276, 21)
                it:SetPoint("TOPLEFT", 2, -24 - (i - 1) * 21)
                it.dot = it:CreateTexture(nil, "ARTWORK")
                it.dot:SetSize(7, 7)
                it.dot:SetPoint("LEFT", 8, 0)
                it.t = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                it.t:SetPoint("LEFT", 22, 0)
                it.v = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                it.v:SetPoint("RIGHT", -8, 0)
                local hl = it:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetColorTexture(1, 1, 1, 0.12)
                menu.items[i] = it
            end
            it.dot:SetColorTexture(r, g, b, 1)
            it.dot:SetShown(now == o[1])
            it.t:SetText(o[2])
            it.v:SetText(o[3] or "")
            it:SetAlpha(o[4] and 0.5 or 1)
            it:SetScript("OnClick", function() if not o[4] then Pick(e, o[1]) end end)
        end
        menu:SetSize(280, 24 + #list * 21 + 5)
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 20, 0)
        menu:Show()
    end
end

---------------------------------------------------------------------------
-- Bargains: auction listings cheaper than what a vendor pays for them (new AH only).
-- Uses the AH's browse search: one request returns the cheapest price of many different items, so a few
-- requests (spaced out, for the "too fast" limit) cover a lot.
---------------------------------------------------------------------------
barg = { running = false, pages = 0, list = {}, seen = {}, pending = {}, checked = 0 }

local function BargainFrom(r)
    local key = r and r.itemKey
    local id = key and key.itemID
    if id then barg.low = barg.low or {} RememberWide(id, r.minPrice, barg.low) end
    if not id or barg.seen[id] then return end
    local name, link, quality, _, _, _, _, _, _, icon, sell, classID = GII(id)
    if not name then
        -- the game hasn't loaded this item yet: ask for it and look again in a moment
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        barg.pending[id] = r
        return
    end
    barg.pending[id] = nil
    barg.seen[id] = true
    barg.checked = barg.checked + 1
    local price = r.minPrice or 0
    local profit = (sell or 0) - price
    if price > 0 and profit >= 1 then
        barg.list[#barg.list + 1] = { id = id, name = name, link = link, icon = icon, price = price, sell = sell,
                                      profit = profit, qty = r.totalQuantity or 1 }
    end
end

-- Waves: one item category at a time, every page of it, one request every 2.5 seconds.
local WAVES = {
    { "Weapons", 2 }, { "Armor", 4 }, { "Consumables", 0 }, { "Trade Goods", 7 }, { "Recipes", 9 },
    { "Reagents", 5 }, { "Containers", 1 }, { "Miscellaneous", 15 }, { "Projectiles", 6 }, { "Quivers", 11 },
}
local STEP = 2.5        -- seconds between requests
local MAX_PAGES = 40    -- per category, just a safety stop

local function Shown()
    local out, min = {}, db.treasurer.bargainMin or 50
    for _, b in ipairs(barg.list) do if b.profit >= min then out[#out + 1] = b end end
    return out
end

local function Progress()
    if not barg.running then return end
    local w = WAVES[barg.wave]
    Status(("Vendor trash - %s: page %d (wave %d of %d) - %d bargain%s so far, %d items checked"):format(w and w[1] or "?", barg.pages,
        barg.wave, #WAVES, #Shown(), #Shown() == 1 and "" or "s", barg.checked))
end

local SendWave   -- below

local function Finish()
    barg.running, barg.done = false, true
    -- give items the game was still loading a couple of chances to come in
    local function Recheck(left)
        local waiting = {}
        for _, r in pairs(barg.pending) do waiting[#waiting + 1] = r end
        for _, r in ipairs(waiting) do BargainFrom(r) end
        table.sort(barg.list, function(a, b) return a.profit > b.profit end)
        local still = 0
        for _ in pairs(barg.pending) do still = still + 1 end
        Status(("Whole auction house checked: %d items have a listing below vendor price, %d of them worth %s+ each."):format(
            #barg.list, #Shown(), Money(db.treasurer.bargainMin or 50)))
        RefreshPanel()
        if still > 0 and left > 0 then C_Timer.After(1.5, function() Recheck(left - 1) end) end
    end
    C_Timer.After(1, function() Recheck(3) end)
end

local function NextStep()
    if not barg.running then return end
    local full = C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults()
    if full or barg.pages >= MAX_PAGES then
        barg.wave = barg.wave + 1
        if barg.wave > #WAVES then Finish() return end
        barg.pages = 0
        C_Timer.After(STEP, function() if barg.running then SendWave() end end)
    else
        C_Timer.After(STEP, function()
            if not barg.running then return end
            barg.pages = barg.pages + 1
            barg.sent, barg.more = GetTime(), true
            Progress()
            if C_AuctionHouse.RequestMoreBrowseResults then pcall(C_AuctionHouse.RequestMoreBrowseResults) end
        end)
    end
end

local function BargainResults(event, added)
    if not barg.running then return end
    barg.sent = nil
    local results = added
    if event ~= "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or type(results) ~= "table" then
        local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
        results = ok and all or {}
    end
    for _, r in ipairs(results) do BargainFrom(r) end
    table.sort(barg.list, function(a, b) return a.profit > b.profit end)
    Progress()
    RefreshPanel()
    NextStep()
end

function SendWave()
    local w = WAVES[barg.wave]
    if not w then Finish() return end
    barg.pages, barg.sent, barg.more = 1, GetTime(), false
    local sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    local query = { searchString = "", sorts = { { sortOrder = sortOrder, reverseSort = false } }, filters = {},
                    itemClassFilters = { { classID = w[2] } } }
    local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, query)
    if not ok then ns.LogError("Treasurer", "browse " .. w[1] .. ": " .. tostring(err)) end
    Progress()
end

-- the AH said "slow down" (or never answered): pause, then pick up the same request again
local function PauseBargains(seconds, why)
    if not barg.running or barg.paused then return end
    barg.paused = true
    Status(("The auction house asked to slow down (%s) - continuing in %ds."):format(why, seconds))
    C_Timer.After(seconds, function()
        barg.paused = false
        if not barg.running then return end
        if barg.more and C_AuctionHouse.RequestMoreBrowseResults then
            barg.sent = GetTime()
            pcall(C_AuctionHouse.RequestMoreBrowseResults)
        else
            SendWave()
        end
    end)
end
ns.TreasurerPauseBargains = PauseBargains

-- a request with no answer for 12 seconds: wait a minute and try it again
local bargWatch = CreateFrame("Frame")
bargWatch:SetScript("OnUpdate", function()
    if barg.running and barg.sent and not barg.paused and GetTime() - barg.sent > 12 then
        barg.sent = nil
        PauseBargains(60, "no answer")
    end
end)

function StartBargains()
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then
        ns.P("vendor trash bargains need the newer auction house.")
        return
    end
    if barg.running then barg.running = false Status("Stopped - click Resume to pick up where you left off.") RefreshPanel() return end
    if scan.running then ns.P("finish the bag scan first.") return end
    if crate.running then ns.P("stop the Favor crate search first.") return end
    if outl.running then ns.P("stop the outlier search first.") return end
    if writ.running then ns.P("stop the writ scan first.") return end
    if PostWait() > 0 then ns.P("the auction house needs a moment - try again when the countdown ends.") return end
    P.mode = "bargains"
    local fresh = IsShiftKeyDown() or barg.done or not barg.wave
    if fresh then
        barg.list, barg.seen, barg.pending, barg.checked, barg.wave, barg.done = {}, {}, {}, 0, 1, false
    end
    barg.running, barg.paused = true, false
    SendWave()
    RefreshPanel()
end

-- show it in Blizzard's Buy tab so you can buy it
function ShowBargain(b)
    if ns.TreasurerTabHide then ns.TreasurerTabHide() end
    local f = AuctionHouseFrame
    local bar = f and f.SearchBar
    if bar and bar.SetSearchText and bar.StartSearch then
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy) end
        pcall(bar.SetSearchText, bar, b.name)
        pcall(bar.StartSearch, bar)
    else
        ns.P("search for " .. (b.link or b.name) .. " in the Buy tab.")
    end
    db.treasurer.flips[b.id] = Now()
    ns.P(("buy %s at %s or less - it sells to a vendor for %s. UglyUI will vendor it for you once it's in your bags."):format(
        b.link or b.name, Money(b.price), Money(b.sell)))
end

local MAX_ROWS = 14
local function MaxRows() return math.max(8, math.floor(((P:GetHeight() or 420) - 160) / 21)) end

---------------------------------------------------------------------------
-- Merchant's Favor: which Waylaid Crate turns the least gold into the most Favor (new AH only).
--   1. one browse search for "Waylaid Crate" lists every crate for sale with its cheapest price
--   2. each crate's tooltip says which bundles fill it ("- 10 Wintersbite")
--   3. each material gets its cheapest price (one browse search each, or a price saved in the last 3 hours)
--   4. the best few picks get a real check: what buying 10 or 20 of it actually costs, cheapest listings first
-- Favor per crate (player reports, Blizzard doesn't publish it): gathered goods 5 / 10 / 15 / 20 by tier,
-- crafted goods (Fabrics, Ingots, Parts) twice that. Crates and materials already in your bags are free.
---------------------------------------------------------------------------
local StartCrates, CrateResults, PauseCrates, CrateRows   -- Merchant's Favor crate finder
-- the Buy tab search lives in the block below but the shopping list and recent buys use it too:
-- declared out here so they can see it (it used to be local to that block, so their clicks hit a nil)
local SearchBuyTab, PickFromSearch, pickAfterSearch
do
crate = { running = false, done = false, list = {}, mats = {}, matQueue = {}, deep = {}, deepQueue = {} }
local TIERS = { Apprentice = 1, Journeyman = 2, Expert = 3, Artisan = 4 }
local CRAFTED = { Fabrics = true, Ingots = true, Parts = true }
local CRATE_PREFIX = "Waylaid Crate:"
local MAT_FRESH = 3 * 3600     -- a saved price younger than this skips its search
local DEEP_PICKS = 6           -- how many of the best picks get the real "buy 20 of it" price check

local function CrateFavor(name)
    local tier
    for w, t in pairs(TIERS) do if name:find(w, 1, true) then tier = t end end
    if not tier then return nil end
    local crafted = false
    for w in pairs(CRAFTED) do if name:find(w, 1, true) then crafted = true end end
    return tier * (crafted and 10 or 5), tier == 4
end

local function TooltipText(id)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, info = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(info) == "table" and info.lines then
            for _, l in ipairs(info.lines) do if l.leftText then out[#out + 1] = l.leftText end end
            if #out > 0 then return table.concat(out, "\n") end
        end
    end
    if not crate.tip then crate.tip = CreateFrame("GameTooltip", "UglyUICrateScan", UIParent, "GameTooltipTemplate") end
    local tip = crate.tip
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    pcall(tip.SetItemByID, tip, id)
    for i = 1, tip:NumLines() do
        local fs = _G["UglyUICrateScanTextLeft" .. i]
        local t = fs and fs:GetText()
        if t then out[#out + 1] = t end
    end
    tip:Hide()
    return table.concat(out, "\n")
end

-- { { n = 10, name = "Wintersbite" }, ... } from "- 10 Wintersbite" lines
local function Bundles(id)
    local text = "\n" .. (TooltipText(id) or "")
    local out = {}
    for n, name in text:gmatch("\n%s*%-%s*(%d+)%s+([^\n]+)") do
        name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+$", "")
        if name ~= "" then out[#out + 1] = { n = tonumber(n), name = name } end
    end
    return out
end

-- what's in your bags, by item name
local function BagCounts()
    local byName, crates = {}, {}
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count = SlotInfo(bag, slot)
            local name = id and GII(id)
            if name then
                byName[name] = (byName[name] or 0) + (count or 1)
                if name:find(CRATE_PREFIX, 1, true) == 1 then crates[id] = name end
            end
        end
    end
    return byName, crates
end

-- cost of buying n from a price ladder { {unit, qty}, ... } (cheapest first); nil if not enough listed
local function LadderCost(ladder, n)
    local cost, left = 0, n
    for _, step in ipairs(ladder) do
        local take = math.min(left, step[2])
        cost, left = cost + take * step[1], left - take
        if left <= 0 then return cost end
    end
    return nil
end

local function MatCost(name, need)
    if need <= 0 then return 0, true end
    local m = crate.mats[name]
    if not m or m.none then return nil end
    local d = m.id and crate.deep[m.id]
    if d then return LadderCost(d, need), true end
    if m.unit then return m.unit * need, false end
end

local function CrateCost(c)
    if c.owned then return 0, true end
    local d = crate.deep[c.id]
    if d then return LadderCost(d, 1), true end
    return c.price, false
end

-- every crate's cheapest bundle, ranked by gold per Favor
local function Rank()
    local have = crate.have or {}
    local level = UnitLevel("player") or 1
    local out = {}
    for _, c in ipairs(crate.list) do
        if db.treasurer.cratesAll or (c.minLevel or 0) <= level then
            local best
            for _, b in ipairs(c.bundles or {}) do
                local owned = have[b.name] or 0
                local need = math.max(0, b.n - owned)
                local fill, exact = MatCost(b.name, need)
                if fill and (not best or fill < best.fill) then
                    best = { b = b, need = need, owned = owned, fill = fill, exact = exact }
                end
            end
            local cprice, cexact = CrateCost(c)
            if best and cprice then
                local total = cprice + best.fill
                out[#out + 1] = { c = c, pick = best, crate = cprice, total = total, per = total / c.favor,
                                  exact = best.exact and cexact }
            end
        end
    end
    table.sort(out, function(a, b) return a.per < b.per end)
    return out
end

local CrateStep   -- below

local function CrateDone()
    crate.running, crate.done, crate.sent = false, true, nil
    local r = Rank()[1]
    if r then
        Status(("Cheapest Favor: %s + %d %s = %s for %d Favor (%s each). Click a row to buy the crate, Shift-click to buy its bundle."):format(
            (r.c.name:gsub(CRATE_PREFIX .. "%s*", "")), r.pick.b.n, r.pick.b.name, Money(r.total), r.c.favor, Money(r.per)))
    else
        Status("No Waylaid Crate could be priced - nothing listed for your level, or their bundles aren't on the auction house.")
    end
    RefreshPanel()
end

local function Send(fn, ...)
    crate.sent = GetTime()
    local ok, err = pcall(fn, ...)
    if not ok then ns.LogError("Treasurer", "crates: " .. tostring(err)) end
end

local function SortsByPrice()
    return { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
end

-- step 1: crates
local function CratesFromResults(results)
    for _, r in ipairs(results or {}) do
        local id = r.itemKey and r.itemKey.itemID
        if id and not crate.ids[id] then
            local name, link, _, _, minLevel, _, _, _, _, icon = GII(id)
            if not name then
                if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                crate.loading[id] = r
            elseif name:find(CRATE_PREFIX, 1, true) == 1 then
                crate.loading[id] = nil
                local favor, guess = CrateFavor(name)
                if favor then
                    crate.ids[id] = true
                    crate.list[#crate.list + 1] = { id = id, name = name, link = link, icon = icon, minLevel = minLevel,
                        price = r.minPrice, qty = r.totalQuantity or 1, favor = favor, guess = guess }
                end
            else
                crate.loading[id] = nil
            end
        end
    end
end

-- step 2: read each crate's bundles, then queue the materials that need a price
local function ReadBundles(tries)
    local _, owned = BagCounts()
    for id, name in pairs(owned) do   -- crates you already have count too, even if nobody sells them
        if not crate.ids[id] then
            local favor, guess = CrateFavor(name)
            if favor then
                crate.ids[id] = true
                local _, link, _, _, minLevel, _, _, _, _, icon = GII(id)
                crate.list[#crate.list + 1] = { id = id, name = name, link = link, icon = icon, minLevel = minLevel,
                    qty = 0, favor = favor, guess = guess }
            end
        end
    end
    local missing = 0
    for _, c in ipairs(crate.list) do
        c.owned = owned[c.id] ~= nil
        if not c.bundles or #c.bundles == 0 then
            c.bundles = Bundles(c.id)
            if #c.bundles == 0 then missing = missing + 1 end
        end
    end
    if missing > 0 and tries > 0 then
        Status(("Reading what fills each crate... (%d still loading)"):format(missing))
        C_Timer.After(1, function() if crate.running then ReadBundles(tries - 1) end end)
        return
    end
    local level = UnitLevel("player") or 1
    local seen = {}
    crate.matQueue = {}
    for _, c in ipairs(crate.list) do
        if db.treasurer.cratesAll or (c.minLevel or 0) <= level then
            for _, b in ipairs(c.bundles) do
                if not seen[b.name] then
                    seen[b.name] = true
                    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                    local id = inst and inst(b.name)
                    local p, age
                    if id then p, age = ns.AHPrice(id) end
                    if p and age and age < MAT_FRESH and not crate.force then
                        crate.mats[b.name] = { id = id, unit = p }
                    else
                        crate.matQueue[#crate.matQueue + 1] = b.name
                    end
                end
            end
        end
    end
    crate.phase, crate.mi = "mats", 0
    CrateStep()
end

-- step 3: one browse search per material
local function MatFromResults(results)
    local want = crate.matQueue[crate.mi]
    if not want then return end
    local wl = want:lower()
    local found, unloaded
    for _, r in ipairs(results or {}) do
        local id = r.itemKey and r.itemKey.itemID
        local name = id and GII(id)
        if not name and id then
            unloaded = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        elseif name and name:lower() == wl and r.minPrice and r.minPrice > 0 then
            if not found or r.minPrice < found.unit then found = { id = id, unit = r.minPrice, qty = r.totalQuantity or 0 } end
        end
    end
    if not found and unloaded and not crate.retried then
        crate.retried = true
        C_Timer.After(1, function()
            if crate.running and crate.phase == "mats" then
                local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
                MatFromResults(ok and all or {})
            end
        end)
        return
    end
    crate.retried = nil
    crate.mats[want] = found or { none = true }
    if found then Remember(found.id, found.unit) end
    C_Timer.After(STEP, function() if crate.running then CrateStep() end end)
end

-- step 4: the real cost of the best few picks (buying the whole bundle, not just the cheapest one)
local function QueueDeep()
    crate.deepQueue = {}
    local q = {}
    for i, r in ipairs(Rank()) do
        if i > DEEP_PICKS then break end
        if not r.c.owned and not crate.deep[r.c.id] then q[r.c.id] = true end
        local m = crate.mats[r.pick.b.name]
        if r.pick.need > 0 and m and m.id and not crate.deep[m.id] then q[m.id] = true end
    end
    for id in pairs(q) do crate.deepQueue[#crate.deepQueue + 1] = id end
    crate.phase, crate.di = "deep", 0
end

local function DeepFromResults(event, arg)
    local id = crate.deepQueue[crate.di]
    if not id then return end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg ~= id then return end
    if event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg) == "table" and arg.itemID and arg.itemID ~= id then return end
    local ladder = {}
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        local n = C_AuctionHouse.GetNumCommoditySearchResults(id) or 0
        for i = 1, math.min(n, 60) do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
            if r and r.unitPrice and r.unitPrice > 0 then ladder[#ladder + 1] = { r.unitPrice, r.quantity or 1 } end
        end
    else
        local key = C_AuctionHouse.MakeItemKey(id)
        local n = C_AuctionHouse.GetNumItemSearchResults(key) or 0
        for i = 1, math.min(n, 100) do
            local r = C_AuctionHouse.GetItemSearchResultInfo(key, i)
            if r and r.buyoutAmount and r.buyoutAmount > 0 then
                local qty = math.max(1, r.quantity or 1)
                ladder[#ladder + 1] = { r.buyoutAmount / qty, qty }
            end
        end
    end
    table.sort(ladder, function(a, b) return a[1] < b[1] end)
    crate.deep[id] = ladder
    crate.sent = nil
    C_Timer.After(STEP, function() if crate.running then CrateStep() end end)
end

CrateStep = function()
    if not crate.running then return end
    if crate.phase == "mats" then
        crate.mi = crate.mi + 1
        local want = crate.matQueue[crate.mi]
        if not want then QueueDeep() return CrateStep() end
        Status(("Pricing materials: %s (%d of %d)"):format(want, crate.mi, #crate.matQueue))
        RefreshPanel()
        Send(C_AuctionHouse.SendBrowseQuery, { searchString = want, sorts = SortsByPrice(), filters = {}, itemClassFilters = {} })
    elseif crate.phase == "deep" then
        crate.di = crate.di + 1
        local id = crate.deepQueue[crate.di]
        if not id then
            -- the real prices can change the order: check the new top picks too (once)
            if not crate.recheck then
                crate.recheck = true
                QueueDeep()
                if #crate.deepQueue > 0 then return CrateStep() end
            end
            CrateDone()
            return
        end
        Status(("Checking what the best picks really cost (%d of %d)..."):format(crate.di, #crate.deepQueue))
        RefreshPanel()
        Send(C_AuctionHouse.SendSearchQuery, C_AuctionHouse.MakeItemKey(id), SortsByPrice(), true)
    end
end

CrateResults = function(event, arg)
    if not crate.running or crate.paused then return end
    if crate.phase == "crates" and (event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED") then
        crate.sent = nil
        local results = arg
        if event ~= "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or type(results) ~= "table" then
            local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
            results = ok and all or {}
        end
        CratesFromResults(results)
        Status(("Found %d kinds of Waylaid Crate..."):format(#crate.list))
        local full = C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults()
        crate.pages = (crate.pages or 1) + 1
        if not full and crate.pages < 10 then
            C_Timer.After(STEP, function()
                if crate.running then crate.sent = GetTime() pcall(C_AuctionHouse.RequestMoreBrowseResults) end
            end)
        else
            crate.phase = "bundles"
            C_Timer.After(1, function()   -- crates the game was still loading
                if not crate.running then return end
                local waiting = {}
                for _, r in pairs(crate.loading) do waiting[#waiting + 1] = r end
                CratesFromResults(waiting)
                ReadBundles(4)
            end)
        end
    elseif crate.phase == "mats" and event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        crate.sent = nil
        local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
        MatFromResults(ok and all or {})
    elseif crate.phase == "deep" and (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED") then
        DeepFromResults(event, arg)
    end
end

-- no answer for 12 seconds (or the AH said slow down): wait, then send the same request again
PauseCrates = function(seconds, why)
    if not crate.running or crate.paused then return end
    crate.paused, crate.sent = true, nil
    Status(("The auction house asked to slow down (%s) - continuing in %ds."):format(why, seconds))
    C_Timer.After(seconds, function()
        crate.paused = false
        if not crate.running then return end
        if crate.phase == "crates" then
            crate.ids, crate.list, crate.loading, crate.pages = {}, {}, {}, 1
            Send(C_AuctionHouse.SendBrowseQuery, { searchString = "Waylaid Crate", sorts = SortsByPrice(), filters = {}, itemClassFilters = {} })
        elseif crate.phase == "mats" then
            crate.mi = crate.mi - 1 CrateStep()
        elseif crate.phase == "deep" then
            crate.di = crate.di - 1 CrateStep()
        end
    end)
end

local crateWatch = CreateFrame("Frame")
crateWatch:SetScript("OnUpdate", function()
    if crate.running and crate.sent and not crate.paused and GetTime() - crate.sent > 12 then
        if crate.phase == "mats" then   -- nothing listed answers with silence sometimes: count it as none
            crate.sent = nil
            crate.mats[crate.matQueue[crate.mi]] = { none = true }
            CrateStep()
        elseif crate.phase == "deep" then
            crate.sent = nil
            CrateStep()
        else
            PauseCrates(30, "no answer")
        end
    end
end)

StartCrates = function()
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then ns.P("the crate finder needs the newer auction house.") return end
    if crate.running then crate.running = false Status("Stopped.") RefreshPanel() return end
    if scan.running then ns.P("finish the bag scan first.") return end
    if barg.running then ns.P("stop the vendor trash bargain search first.") return end
    if outl.running then ns.P("stop the outlier search first.") return end
    if writ.running then ns.P("stop the writ scan first.") return end
    P.mode = "crates"
    crate.running, crate.paused, crate.done, crate.recheck, crate.retried = true, false, false, nil, nil
    crate.ids, crate.list, crate.loading, crate.mats, crate.deep, crate.pages = {}, {}, {}, {}, {}, 1
    crate.phase, crate.force = "crates", IsShiftKeyDown()
    crate.have = BagCounts()
    Status("Looking up every Waylaid Crate for sale...")
    RefreshPanel()
    Send(C_AuctionHouse.SendBrowseQuery, { searchString = "Waylaid Crate", sorts = SortsByPrice(), filters = {}, itemClassFilters = {} })
end

-- Bring an item up at the auction house. With its item ID: straight to its buy page (the page you get by
-- clicking a search result). Otherwise, or if that fails: a name search in the Buy tab.
-- Dec 21 2026: a name search in the Buy tab first (always shows something), then, when the results come back,
-- open the item's own buy page from the REAL result row. Selecting a made-up row "worked" without errors on
-- WoW Forever but showed nothing, so the shopping list and recent buys seemed to do nothing.
-- pickAfterSearch = { id = itemID, t = GetTime() }: open this one when the name search returns
SearchBuyTab = function(name, id, tries)
    if ns.TreasurerTabHide then ns.TreasurerTabHide() end
    if not name and id then name = GII(id) end
    if not name and id then
        -- the game hasn't loaded the item's name yet: ask for it and try again in a moment
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        if (tries or 0) < 4 then
            C_Timer.After(0.4, function() ns.Guard("Treasurer", SearchBuyTab, nil, id, (tries or 0) + 1) end)
        else
            ns.P("couldn't get that item's name from the game yet - try clicking it again in a second.")
        end
        return
    end
    local f = AuctionHouseFrame
    local bar = f and f.SearchBar
    if f and f:IsShown() and bar and bar.SetSearchText and bar.StartSearch then
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy) end
        pcall(bar.SetSearchText, bar, name)
        pickAfterSearch = id and { id = id, t = GetTime() } or nil
        local ok, err = pcall(bar.StartSearch, bar)
        if not ok then
            pickAfterSearch = nil
            if ns.DebugNote then ns.DebugNote("Treasurer: Buy tab search failed - " .. tostring(err)) end
            ns.P("search for " .. name .. " in the Buy tab.")
        end
    elseif AuctionFrame and AuctionFrame:IsShown() and BrowseName then
        if AuctionFrameTab1 and AuctionFrameTab_OnClick then pcall(AuctionFrameTab_OnClick, AuctionFrameTab1) end
        BrowseName:SetText(name or "")
        if AuctionFrameBrowse_Search then pcall(AuctionFrameBrowse_Search) end
    else
        ns.P("search for " .. (name or "it") .. " in the Buy tab.")
    end
end
-- the name search came back: open the matching item's buy page (a real row, so the game fills in the listings)
PickFromSearch = function()
    local want = pickAfterSearch
    if not want then return end
    if GetTime() - want.t > 10 then pickAfterSearch = nil return end
    local f = AuctionHouseFrame
    if not (f and f:IsShown() and f.SelectBrowseResult and C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return end
    for _, r in ipairs(results) do
        if r.itemKey and r.itemKey.itemID == want.id then
            pickAfterSearch = nil
            local ok2, err = pcall(f.SelectBrowseResult, f, r)
            if not ok2 and ns.DebugNote then ns.DebugNote("Treasurer: opening the buy page failed - " .. tostring(err)) end
            return
        end
    end
end
function ns.TreasurerFindOnAH(id, name)
    if not name and id then name = GII(id) end
    if name or id then SearchBuyTab(name, id) end
end

local function ShowCrate(r, material)
    if material then
        SearchBuyTab(r.pick.b.name)
        ns.P(("buy %d %s%s for %s."):format(r.pick.need, r.pick.b.name,
            r.pick.owned > 0 and (" (you have %d)"):format(r.pick.owned) or "", Money(r.pick.fill)))
    else
        SearchBuyTab(r.c.name)
        ns.P(("%s: %s, then fill it with %d %s (%s) - %d Merchant's Favor. Shift-click the row to find the %s."):format(
            r.c.link or r.c.name, r.c.owned and "you have one" or ("buy one for " .. Money(r.crate)), r.pick.b.n, r.pick.b.name,
            Money(r.pick.fill), r.c.favor, r.pick.b.name))
    end
end

local function CrateTooltip(row, r)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if r.c.link then pcall(GameTooltip.SetHyperlink, GameTooltip, r.c.link) else GameTooltip:AddLine(r.c.name) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Merchant's Favor", r.c.favor .. (r.c.guess and " (expected)" or ""), 1, 0.82, 0, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Crate", r.c.owned and "in your bags" or Money(r.crate), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(("Fill: %d %s"):format(r.pick.b.n, r.pick.b.name), Money(r.pick.fill), 1, 1, 1, 1, 1, 1)
    if r.pick.owned > 0 then GameTooltip:AddLine(("  you have %d - only %d to buy"):format(r.pick.owned, r.pick.need), 0.6, 0.9, 0.6) end
    GameTooltip:AddDoubleLine("Total", Money(r.total), 0.2, 1, 0.2, 0.2, 1, 0.2)
    GameTooltip:AddDoubleLine("Per Favor", Money(r.per), 0.2, 1, 0.2, 0.2, 1, 0.2)
    -- the other bundles for comparison
    local others = {}
    for _, b in ipairs(r.c.bundles or {}) do
        if b ~= r.pick.b then
            local cost = MatCost(b.name, math.max(0, b.n - ((crate.have or {})[b.name] or 0)))
            others[#others + 1] = { b = b, cost = cost }
        end
    end
    if #others > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Other ways to fill it:", 0.7, 0.7, 0.7)
        for _, o in ipairs(others) do
            GameTooltip:AddDoubleLine(("  %d %s"):format(o.b.n, o.b.name), o.cost and Money(o.cost) or "|cff888888none listed|r", 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
        end
    end
    if not r.exact then
        GameTooltip:AddLine("Estimate from the cheapest listing - buying a whole bundle can cost a bit more.", 0.6, 0.6, 0.6, true)
    end
    if (r.c.minLevel or 0) > (UnitLevel("player") or 1) then
        GameTooltip:AddLine(("You can open it at level %d."):format(r.c.minLevel), 1, 0.3, 0.3)
    end
    GameTooltip:AddLine("Click: find the crate in the Buy tab.  Shift-click: find its bundle.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

CrateRows = function()
    local list = Rank()
    MAX_ROWS = MaxRows()
    for i = MAX_ROWS + 1, #rows do rows[i]:Hide() end
    for i = 1, MAX_ROWS do
        local r = list[i]
        local row = Row(i)
        row.e, row.bargain, row.crate, row.outlier = nil, nil, r, nil
        if r then
            row.icon:SetTexture(r.c.icon)
            row.name:SetText(r.c.name:gsub(CRATE_PREFIX .. "%s*", "") .. (r.c.owned and " |cff66ccff(have)|r" or ""))
            row.val:SetText(("%d %s"):format(r.pick.b.n, r.pick.b.name))
            row.call:SetText(("|cffffd200%d|r  %s%s"):format(r.c.favor, r.exact and "|cff33ff33" or "|cffaaffaa~", Money(r.per)))
            row:Show()
        else
            row:Hide()
        end
    end
    local level = UnitLevel("player") or 1
    P.total:SetText(#list > 0 and ("%d crate%s %s - Favor and gold per Favor (crate + bundle). ~ = estimate."):format(
        #list, #list == 1 and "" or "s", db.treasurer.cratesAll and "of any level" or ("you can open at level " .. level))
        or (crate.running and "" or "Nothing priced yet."))
    postBtn.t:SetText(crate.running and "Working... (click the crates button to stop)" or "Click a crate to buy it, Shift-click to buy its bundle")
    postBtn:SetScript("OnClick", nil)
    postBtn:Disable() postBtn:SetAlpha(0.5)
end

P.crateBtn = SmallBtn(P, 120, 24, "Favor crates", function()
    if not crate.running and crate.done and not IsShiftKeyDown() then   -- already priced: just switch views
        P.mode = P.mode == "crates" and "bags" or "crates"
        RefreshPanel()
        return
    end
    StartCrates()
end, "Merchant's Favor: finds the Waylaid Crate (plus the bundle that fills it) that costs the least gold per Favor. "
    .. "Crates and materials already in your bags count as free. Takes a minute - it searches slowly so the auction house "
    .. "doesn't lock you out. Click to stop. After it's done, click to switch between this and your bag list; "
    .. "Shift-click to search again (re-prices everything).")
P.crateBtn:SetPoint("TOPRIGHT", -10, -8)
P.CrateTip, P.CrateClick = CrateTooltip, ShowCrate
end

---------------------------------------------------------------------------
-- Outliers: one listing priced way under everyone else's (new AH only).
--   1. the browse search (same waves as the bargains) gives every item's cheapest price and how many are up
--   2. items with plenty posted get a real look at their listings, cheapest first: one or two cheap ones
--      with the rest sitting much higher = an outlier. Buy it, relist it near the others.
-- What a normal price looks like is remembered per item (db.treasurer.typical), so later runs check the
-- suspicious ones first: a cheapest price far under the usual one.
---------------------------------------------------------------------------
do
outl = { running = false, done = false, list = {}, seen = {}, cands = {}, queue = {}, qi = 0, checked = 0 }
local OUTLIER_STEPS = { 1000, 5000, 10000, 50000, 200000 }   -- copper: smallest flip profit to show (10s ... 20g)
local DEEP_MAX = 80          -- listing checks per run (2.5 s each); click again to keep going
local TYPICAL_FRESH = 3 * 24 * 3600

local function T() return db.treasurer end

-- browse result -> candidate
local function Candidate(r)
    local key = r and r.itemKey
    local id = key and key.itemID
    if id then outl.low = outl.low or {} RememberWide(id, r.minPrice, outl.low) end
    if not id or (r.totalQuantity or 0) < (T().outlierPosted or 4) then return end
    local sk = id .. ":" .. (key.itemSuffix or 0) .. ":" .. (key.itemLevel or 0)
    if outl.seen[sk] then return end
    outl.seen[sk] = true
    local price = r.minPrice or 0
    if price <= 0 then return end
    local ty = T().typical[id]
    local fresh = ty and (Now() - (ty.t or 0)) < TYPICAL_FRESH
    if fresh and price >= ty.p * (1 - (T().outlierPct or 40) / 100) then return end   -- cheapest looks normal: skip
    -- suspects (cheapest far under the usual price) first, then unknown items, priciest first
    local score = fresh and (1e12 + (ty.p - price)) or price
    outl.cands[#outl.cands + 1] = { id = id, key = key, min = price, qty = r.totalQuantity, score = score }
end

-- unit price ladder { {unit, qty, mine}, ... } -> outlier entry or nil
local function OJudge(id, ladder)
    table.sort(ladder, function(a, b) return a[1] < b[1] end)
    local others = {}
    for _, l in ipairs(ladder) do if not l[3] then others[#others + 1] = l end end
    if #others < 4 then return end
    local cheap = others[1][1]
    -- the cheap cluster: listings within 10% of the cheapest
    local nCheap, qCheap, qAll = 0, 0, 0
    for _, l in ipairs(others) do
        qAll = qAll + l[2]
        if l[1] <= cheap * 1.1 then nCheap, qCheap = nCheap + 1, qCheap + l[2] end
    end
    if nCheap > 2 or qCheap > math.max(5, qAll * 0.25) then return end   -- lots of them that cheap: that's the price
    if #others - nCheap < 3 then return end
    -- typical price: quantity-weighted median of everything above the cheap cluster
    local rest, half, run, typical = {}, 0, 0, nil
    for i = nCheap + 1, #others do rest[#rest + 1] = others[i] half = half + others[i][2] end
    half = half / 2
    for _, l in ipairs(rest) do run = run + l[2] if run >= half then typical = l[1] break end end
    if not typical then return end
    T().typical[id] = { p = math.floor(typical), t = Now() }
    if cheap > typical * (1 - (T().outlierPct or 40) / 100) then return end
    local nextUp = rest[1][1]
    local profit = math.floor((nextUp - 1) * AH_CUT - cheap)   -- buy it, relist it just under the next one up
    return { cheap = cheap, typical = typical, nextUp = nextUp, nCheap = nCheap, qCheap = qCheap, profit = profit,
             pct = math.floor((1 - cheap / typical) * 100 + 0.5), listings = #others }
end

local function Shown()
    local out, min = {}, T().outlierMin or 5000
    for _, o in ipairs(outl.list) do if o.profit * o.qCheap >= min then out[#out + 1] = o end end
    return out
end

local function Progress()
    if not outl.running then return end
    if outl.phase == "browse" then
        local w = WAVES[outl.wave]
        Status(("Outliers - looking over %s: page %d (wave %d of %d), %d items with %d+ posted"):format(w and w[1] or "?",
            outl.pages or 1, outl.wave, #WAVES, #outl.cands, T().outlierPosted or 4))
    else
        Status(("Outliers - checking listings %d of %d: %d found so far"):format(outl.qi, #outl.queue, #Shown()))
    end
end

local Step   -- below

local function Done(why)
    outl.running, outl.sent = false, nil
    local left = #outl.queue - outl.qi
    outl.done = outl.phase == "deep" and left <= 0
    table.sort(outl.list, function(a, b) return a.profit * a.qCheap > b.profit * b.qCheap end)
    Status(why or (left > 0 and ("Checked %d items - %d more to go: click Outliers to keep going."):format(outl.checked, left)
        or ("Done: checked %d items' listings, %d outlier%s."):format(outl.checked, #outl.list, #outl.list == 1 and "" or "s")))
    RefreshPanel()
end

local function Send(fn, ...)
    outl.sent = GetTime()
    local ok, err = pcall(fn, ...)
    if not ok then ns.LogError("Treasurer", "outliers: " .. tostring(err)) end
end

local function Sorts()
    local so = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    return { { sortOrder = so, reverseSort = false } }
end

local function SendWave()
    local w = WAVES[outl.wave]
    outl.pages, outl.more = 1, false
    Progress()
    Send(C_AuctionHouse.SendBrowseQuery, { searchString = "", sorts = Sorts(), filters = {}, itemClassFilters = { { classID = w[2] } } })
end

local function StartDeep()
    table.sort(outl.cands, function(a, b) return a.score > b.score end)
    outl.queue, outl.qi, outl.phase = outl.cands, 0, "deep"
    Step()
end

Step = function()
    if not outl.running then return end
    if outl.phase == "browse" then
        local full = C_AuctionHouse.HasFullBrowseResults and C_AuctionHouse.HasFullBrowseResults()
        if full or (outl.pages or 1) >= MAX_PAGES then
            outl.wave = outl.wave + 1
            if outl.wave > #WAVES then C_Timer.After(STEP, function() if outl.running then StartDeep() end end) return end
            C_Timer.After(STEP, function() if outl.running then SendWave() end end)
        else
            C_Timer.After(STEP, function()
                if not outl.running then return end
                outl.pages, outl.more = (outl.pages or 1) + 1, true
                Progress()
                Send(C_AuctionHouse.RequestMoreBrowseResults)
            end)
        end
        return
    end
    -- deep: one item's listings at a time
    if outl.qi - (outl.runStart or 0) >= DEEP_MAX then Done() return end
    outl.qi = outl.qi + 1
    local c = outl.queue[outl.qi]
    if not c then Done() return end
    outl.cur = c
    Progress()
    RefreshPanel()
    Send(C_AuctionHouse.SendSearchQuery, c.key, Sorts(), true)
end

local function Ladder(event, c)
    local ladder = {}
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        local n = C_AuctionHouse.GetNumCommoditySearchResults(c.id) or 0
        for i = 1, math.min(n, 60) do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo(c.id, i)
            if r and r.unitPrice and r.unitPrice > 0 then
                local mine = (r.numOwnerItems or 0) > 0
                ladder[#ladder + 1] = { r.unitPrice, math.max(1, (r.quantity or 1) - (r.numOwnerItems or 0)), mine and r.numOwnerItems >= (r.quantity or 1) }
            end
        end
    else
        local n = C_AuctionHouse.GetNumItemSearchResults(c.key) or 0
        for i = 1, math.min(n, 100) do
            local r = C_AuctionHouse.GetItemSearchResultInfo(c.key, i)
            if r and r.buyoutAmount and r.buyoutAmount > 0 then
                local qty = math.max(1, r.quantity or 1)
                ladder[#ladder + 1] = { r.buyoutAmount / qty, qty, r.containsOwnerItem or r.containsAccountItem }
            end
        end
    end
    return ladder
end

OutlierResults = function(event, arg)
    if not outl.running or outl.paused then return end
    if outl.phase == "browse" and (event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED") then
        outl.sent = nil
        local results = arg
        if event ~= "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" or type(results) ~= "table" then
            local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
            results = ok and all or {}
        end
        for _, r in ipairs(results) do Candidate(r) end
        Progress()
        Step()
    elseif outl.phase == "deep" and (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED") then
        local c = outl.cur
        if not c then return end
        if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg ~= c.id then return end
        if event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg) == "table" and arg.itemID and arg.itemID ~= c.id then return end
        outl.sent, outl.cur = nil, nil
        outl.checked = outl.checked + 1
        local o = OJudge(c.id, Ladder(event, c))
        if o then
            local name, link, _, _, _, _, _, _, _, icon = GII(c.id)
            o.id, o.name, o.link, o.icon, o.posted = c.id, name or ("item " .. c.id), link, icon, c.qty
            outl.list[#outl.list + 1] = o
            table.sort(outl.list, function(a, b) return a.profit * a.qCheap > b.profit * b.qCheap end)
        end
        C_Timer.After(STEP, function() if outl.running then Step() end end)
    end
end

PauseOutliers = function(seconds, why)
    if not outl.running or outl.paused then return end
    outl.paused, outl.sent = true, nil
    Status(("The auction house asked to slow down (%s) - continuing in %ds."):format(why, seconds))
    C_Timer.After(seconds, function()
        outl.paused = false
        if not outl.running then return end
        if outl.phase == "browse" then
            if outl.more then Send(C_AuctionHouse.RequestMoreBrowseResults) else SendWave() end
        else
            outl.qi = outl.qi - 1 Step()
        end
    end)
end

local watch = CreateFrame("Frame")
watch:SetScript("OnUpdate", function()
    if outl.running and outl.sent and not outl.paused and GetTime() - outl.sent > 12 then
        if outl.phase == "deep" then outl.sent, outl.cur = nil, nil Step()   -- no answer: skip that one
        else PauseOutliers(60, "no answer") end
    end
end)

StartOutliers = function()
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then ns.P("the outlier finder needs the newer auction house.") return end
    if outl.running then Done("Stopped - click Outliers to pick up where you left off.") return end
    if scan.running then ns.P("finish the bag scan first.") return end
    if barg.running then ns.P("stop the vendor trash bargain search first.") return end
    if crate.running then ns.P("stop the Favor crate search first.") return end
    if writ.running then ns.P("stop the writ scan first.") return end
    if PostWait() > 0 then ns.P("the auction house needs a moment - try again when the countdown ends.") return end
    P.mode = "outliers"
    local fresh = IsShiftKeyDown() or outl.done or not outl.phase
    if fresh then
        outl.list, outl.seen, outl.cands, outl.queue, outl.qi, outl.checked = {}, {}, {}, {}, 0, 0
        outl.phase, outl.wave, outl.done = "browse", 1, false
    end
    outl.running, outl.paused, outl.runStart = true, false, outl.qi
    if outl.phase == "browse" then SendWave() else Step() end
    RefreshPanel()
end

local function OutlierTip(row, o)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if o.link then pcall(GameTooltip.SetHyperlink, GameTooltip, o.link) else GameTooltip:AddLine(o.name) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(o.nCheap == 1 and "The cheap one" or ("The cheap ones (" .. o.nCheap .. ")"),
        Money(o.cheap) .. " each" .. (o.qCheap > 1 and (" x" .. o.qCheap) or ""), 0.2, 1, 0.2, 0.2, 1, 0.2)
    GameTooltip:AddDoubleLine("Next one up", Money(o.nextUp) .. " each", 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Usual price", Money(o.typical) .. " each", 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Under the usual price by", o.pct .. "%", 1, 0.82, 0, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("Flip profit", Money(o.profit * o.qCheap) .. (o.qCheap > 1 and (" (" .. Money(o.profit) .. " each)") or ""),
        0.2, 1, 0.2, 0.2, 1, 0.2)
    GameTooltip:AddLine(("Buy it and relist it just under the next one up (after the 5%% cut). %d listings looked at."):format(o.listings),
        0.7, 0.7, 0.7, true)
    GameTooltip:AddLine("Prices move - check the Buy tab before you buy. Click to open it there.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function OutlierClick(o)
    if ns.TreasurerTabHide then ns.TreasurerTabHide() end
    local f = AuctionHouseFrame
    local bar = f and f.SearchBar
    if bar and bar.SetSearchText and bar.StartSearch then
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy) end
        pcall(bar.SetSearchText, bar, o.name)
        pcall(bar.StartSearch, bar)
    end
    ns.P(("%s: buy the one%s at %s, relist under %s."):format(o.link or o.name, o.qCheap > 1 and "s" or "", Money(o.cheap), Money(o.nextUp)))
end

OutlierRows = function()
    local shown = Shown()
    MAX_ROWS = MaxRows()
    for i = MAX_ROWS + 1, #rows do rows[i]:Hide() end
    local total = 0
    for _, o in ipairs(shown) do total = total + o.profit * o.qCheap end
    for i = 1, MAX_ROWS do
        local o = shown[i]
        local row = Row(i)
        row.e, row.bargain, row.crate, row.outlier = nil, nil, nil, o
        if o then
            row.icon:SetTexture(o.icon)
            row.name:SetText(o.name .. (" |cff888888(%d up)|r"):format(o.posted or 0))
            row.val:SetText(Money(o.cheap) .. " |cff888888vs|r " .. Money(o.typical))
            row.call:SetText(("|cffff8c33-%d%%|r |cff33ff33+%s|r"):format(o.pct, Money(o.profit * o.qCheap)))
            row:Show()
        else
            row:Hide()
        end
    end
    local hidden = #outl.list - #shown
    P.total:SetText(#shown > 0 and ("%d outlier%s - about |cff33ff33%s|r if you flip them all%s"):format(#shown, #shown == 1 and "" or "s",
            Money(total), hidden > 0 and ("  |cff888888(%d under %s hidden)|r"):format(hidden, Money(T().outlierMin or 5000)) or "")
        or (outl.running and "" or (#outl.list > 0 and ("No outliers worth %s+ - Shift-click the %s button to lower it."):format(
            Money(T().outlierMin or 5000), Money(T().outlierMin or 5000)) or "No outliers found yet.")))
    postBtn.t:SetText(outl.running and "Working... (click Outliers to stop)" or "Click an outlier to find it in the Buy tab")
    postBtn:SetScript("OnClick", nil)
    postBtn:Disable() postBtn:SetAlpha(0.5)
end

P.outlBtn = SmallBtn(P, 80, 24, "Outliers", function()
    if not outl.running and P.mode ~= "outliers" and (outl.done or #outl.list > 0) and not IsShiftKeyDown() then
        P.mode = "outliers" RefreshPanel() return      -- results from before: just show them
    end
    if not outl.running and P.mode == "outliers" and outl.done and not IsShiftKeyDown() then P.mode = "bags" RefreshPanel() return end
    StartOutliers()
end, "Outliers: items with plenty posted where one or two listings sit way under all the others. Buy the cheap one, "
    .. "relist it near the rest. Goes over the whole auction house, then looks at the listings of the likely ones "
    .. "(" .. DEEP_MAX .. " per click, slowly so you don't get locked out). Click to stop or keep going; Shift-click: start over.")
-- all the scanners on one row: Scan my bags, [setting], Vendor trash bargains, Outliers, Favor crates
P.outlBtn:SetPoint("LEFT", bargBtn, "RIGHT", 6, 0)
P.crateBtn:ClearAllPoints()
P.crateBtn:SetPoint("LEFT", P.outlBtn, "RIGHT", 6, 0)
P.OutlierTip, P.OutlierClick, P.OutlierSteps = OutlierTip, OutlierClick, OUTLIER_STEPS
end

---------------------------------------------------------------------------
-- Writ scanner: pick the zones you'd turn Craftsman's Writs in at, and it prices every writ whose customer
-- stands there - the writ itself and the item it asks for (one browse search each, new AH only) - then
-- lists them cheapest first, so you can buy the cheap ones and compare zones.
-- Customers and tiers: the WoW Forever writ lists (Wowhead's writ guide, talentsforever.com), Dec 2026.
-- Reputation per writ after the Dec 8 hotfix: Journeyman 175, Expert 225, Artisan 300. Each writ asks for
-- one item, except Crafted Solid Shot (200). A writ can be turned in once per character.
---------------------------------------------------------------------------
do
writ = { running = false, queue = {}, qi = 0, view = "zones", offset = 0 }
local WRIT_PREFIX = "Craftsman's Writ: "
local REP = { J = 175, E = 225, A = 300 }
local TIER = { J = "Journeyman", E = "Expert", A = "Artisan" }
local UNKNOWN = "Customer not found yet"
local FRESH = 3600        -- a writ price younger than this isn't searched again (Shift-click to redo)
local SORTS = { "profit", "total", "item", "rep" }
local SORT_IDX = { profit = 1, total = 2, item = 3, rep = 4 }
local SORT_LABEL = { profit = "profit", total = "writ + item", item = "item only", rep = "gold per rep" }
-- Coin Pouch estimate (copper): the settings on /ugly > Treasurer, in silver. Pouches pay up to 1g / 2g50s / 6g
-- (Journeyman / Expert / Artisan, Dec 8 2026 hotfix); the defaults are about 70% of that.
local POUCH_DEFAULT = { J = 70, E = 175, A = 420 }
local function Pouch(tier)
    local v = db.treasurer["writPouch" .. tier]
    return math.floor((tonumber(v) or POUCH_DEFAULT[tier] or 0) * 100)
end

-- item, how many, tier, profession, customer, customer's zone ("" = nobody has found the customer yet)
local WRITS = {
    { "Flask of Chromatic Resistance", 1, "A", "Alchemy", "", "" },
    { "Draught of Water Breathing", 1, "J", "Alchemy", "Kixxle", "Wetlands" },
    { "Elixir of Defense", 1, "J", "Alchemy", "Rizzle Brassbolts", "Thousand Needles" },
    { "Elixir of Lesser Agility", 1, "J", "Alchemy", "Ziz Fizziks", "Stonetalon Mountains" },
    { "Elixir of Ogre's Strength", 1, "J", "Alchemy", "Sos'mol", "Alterac Mountains" },
    { "Elixir of Wisdom", 1, "J", "Alchemy", "Muggol Breezebeard", "Arathi Highlands" },
    { "Free Action Potion", 1, "J", "Alchemy", "Webbed Mudsnout Gnoll", "Hillsbrad Foothills" },
    { "Lesser Mana Potion", 1, "J", "Alchemy", "Ash'alari", "Ashenvale" },
    { "Lesser Troll's Blood Elixir", 1, "J", "Alchemy", "Short John Mithril", "Stranglethorn Vale" },
    { "Shadow Protection Potion", 1, "J", "Alchemy", "Kzixx", "Duskwood" },
    { "Catseye Draught", 1, "E", "Alchemy", "Scout Raroul", "Feralas" },
    { "Elixir of Agility", 1, "E", "Alchemy", "Juo", "The Hinterlands" },
    { "Fire Protection Potion", 1, "E", "Alchemy", "Durganon", "Searing Gorge" },
    { "Frost Protection Potion", 1, "E", "Alchemy", "Lotwil Veriatus", "Badlands" },
    { "Goblin Rocket Fuel", 1, "E", "Alchemy", "Alchemist Pestlezugg", "Tanaris" },
    { "Great Rage Potion", 1, "E", "Alchemy", "Dendrite Starblaze", "Moonglade" },
    { "Lesser Invisibility Potion", 1, "E", "Alchemy", "Centaur Pariah", "Desolace" },
    { "Lesser Stoneshield Potion", 1, "E", "Alchemy", "Mudcrush Durtfeet", "Dustwallow Marsh" },
    { "Mana Potion", 1, "E", "Alchemy", "Spek", "Riverglades" },
    { "Nature Protection Potion", 1, "E", "Alchemy", "Greta Mosshoof", "Felwood" },
    { "Shadow Oil", 1, "E", "Alchemy", "Mukomonji", "Swamp of Sorrows" },
    { "Wildvine Potion", 1, "E", "Alchemy", "Spark Nilminer", "Un'Goro Crater" },
    { "Distilled Firewater", 1, "A", "Alchemy", "Bor'dorc", "Winterspring" },
    { "Draught of Detect Demon", 1, "A", "Alchemy", "Hastings", "Deadwind Pass" },
    { "Dreamless Sleep Potion", 1, "A", "Alchemy", "Kum'isha the Collector", "Blasted Lands" },
    { "Gift of Arthas", 1, "A", "Alchemy", "Adon", "Eastern Plaguelands" },
    { "Greater Fire Protection Potion", 1, "A", "Alchemy", "Gorzeeki Wildeyes", "Burning Steppes" },
    { "Limited Invulnerability Potion", 1, "A", "Alchemy", "Jarund Stoutstrider", "Silithus" },
    { "Major Rejuvenation Potion", 1, "A", "Alchemy", "Kirala Fairgrass", "Western Plaguelands" },
    { "Potion of Demonslaying", 1, "A", "Alchemy", "Archmage Xylem", "Azshara" },
    { "Big Bronze Knife", 1, "J", "Blacksmithing", "\"Plucky\" Johnson", "Thousand Needles" },
    { "Golden Rod", 1, "J", "Blacksmithing", "Muggol Breezebeard", "Arathi Highlands" },
    { "Green Iron Boots", 1, "J", "Blacksmithing", "Kixxle", "Wetlands" },
    { "Green Iron Gauntlets", 1, "J", "Blacksmithing", "\"Sea Wolf\" MacKinley", "Stranglethorn Vale" },
    { "Heavy Bronze Mace", 1, "J", "Blacksmithing", "Gorgrash", "Hillsbrad Foothills" },
    { "Iridescent Hammer", 1, "J", "Blacksmithing", "Cowardly Peon", "Ashenvale" },
    { "Pearl-Handled Dagger", 1, "J", "Blacksmithing", "Alan Sneeks", "Alterac Mountains" },
    { "Rough Bronze Leggings", 1, "J", "Blacksmithing", "Ziz Fizziks", "Stonetalon Mountains" },
    { "Silver Skeleton Key", 1, "J", "Blacksmithing", "Battered Trunk (a chest)", "Duskwood" },
    { "Blue Glittering Axe", 1, "E", "Blacksmithing", "Scout Raroul", "Feralas" },
    { "Golden Scale Coif", 1, "E", "Blacksmithing", "Spek", "Riverglades" },
    { "Golden Scale Gauntlets", 1, "E", "Blacksmithing", "Gilveradin Sunchaser", "The Hinterlands" },
    { "Heavy Mithril Axe", 1, "E", "Blacksmithing", "Torwa Pathfinder", "Un'Goro Crater" },
    { "Inlaid Mithril Cylinder", 1, "E", "Blacksmithing", "Bibbly F'utzbuckle", "Desolace" },
    { "Moonsteel Broadsword", 1, "E", "Blacksmithing", "Meliri", "Moonglade" },
    { "Ornate Mithril Shoulders", 1, "E", "Blacksmithing", "Taronn Redfeather", "Felwood" },
    { "Solid Sharpening Stone", 1, "E", "Blacksmithing", "Master Smith Burninate", "Searing Gorge" },
    { "Steel Plate Helm", 1, "E", "Blacksmithing", "Furious Shadowforge Digger", "Badlands" },
    { "Steel Weapon Chain", 1, "E", "Blacksmithing", "Ugbert", "Dustwallow Marsh" },
    { "Truesilver Rod", 1, "E", "Blacksmithing", "Spigot Operator Luglunket", "Tanaris" },
    { "Wicked Mithril Blade", 1, "E", "Blacksmithing", "Mukomonji", "Swamp of Sorrows" },
    { "Arcanite Skeleton Key", 1, "A", "Blacksmithing", "", "" },
    { "Darkrune Gauntlets", 1, "A", "Blacksmithing", "", "" },
    { "Ebon Shiv", 1, "A", "Blacksmithing", "Xizzer Fizzbolt", "Winterspring" },
    { "Huge Thorium Battleaxe", 1, "A", "Blacksmithing", "", "" },
    { "Imperial Plate Chest", 1, "A", "Blacksmithing", "", "" },
    { "Mithril Spurs", 1, "A", "Blacksmithing", "Calliard", "Deadwind Pass" },
    { "Orcish War Leggings", 1, "A", "Blacksmithing", "Ugkragg", "Burning Steppes" },
    { "Radiant Belt", 1, "A", "Blacksmithing", "Kum'isha the Collector", "Blasted Lands" },
    { "Radiant Circlet", 1, "A", "Blacksmithing", "Rayan Dawnrisen", "Azshara" },
    { "Big Bronze Bomb", 1, "J", "Engineering", "Razzeric", "Thousand Needles" },
    { "Crafted Solid Shot", 200, "J", "Engineering", "Kixxle", "Wetlands" },
    { "Explosive Sheep", 1, "J", "Engineering", "Alyce", "Arathi Highlands" },
    { "Gnomish Universal Remote", 1, "J", "Engineering", "Scooty", "Stranglethorn Vale" },
    { "Minor Recombobulator", 1, "J", "Engineering", "Kzixx", "Duskwood" },
    { "Moonsight Rifle", 1, "J", "Engineering", "Grembly", "Ashenvale" },
    { "Ornate Spyglass", 1, "J", "Engineering", "Alan Sneeks", "Alterac Mountains" },
    { "Practice Lock", 1, "J", "Engineering", "Gorgrash", "Hillsbrad Foothills" },
    { "Shadow Goggles", 1, "J", "Engineering", "Ziz Fizziks", "Stonetalon Mountains" },
    { "Advanced Target Dummy", 1, "E", "Engineering", "Bibbly F'utzbuckle", "Desolace" },
    { "Catseye Ultra Goggles", 1, "E", "Engineering", "Scout Raroul", "Feralas" },
    { "Craftsman's Monocle", 1, "E", "Engineering", "The Ravenous", "Dustwallow Marsh" },
    { "Dark Iron Bomb", 1, "E", "Engineering", "Gibbert", "Un'Goro Crater" },
    { "Fire Goggles", 1, "E", "Engineering", "Durganon", "Searing Gorge" },
    { "Flash Bomb", 1, "E", "Engineering", "Spek", "Riverglades" },
    { "Goblin Land Mine", 1, "E", "Engineering", "Jessir Moonbow", "Felwood" },
    { "Gyromatic Micro-Adjuster", 1, "E", "Engineering", "Jhordy Lapforge", "Tanaris" },
    { "Mechanical Dragonling", 1, "E", "Engineering", "Garyanne Fleezlebop", "Badlands" },
    { "Mechanical Repair Kit", 1, "E", "Engineering", "Rhapsody Shindigger", "The Hinterlands" },
    { "Mithril Frag Bomb", 1, "E", "Engineering", "Bullets Bigblast", "Swamp of Sorrows" },
    { "Unstable Trigger", 1, "E", "Engineering", "Narianna", "Moonglade" },
    { "Field Repair Bot 74A", 1, "A", "Engineering", "Kaylaena Springwhisper", "Mount Hyjal" },
    { "Gnomish Alarm-O-Bot", 1, "A", "Engineering", "Hastings", "Deadwind Pass" },
    { "Goblin Jumper Cables XL", 1, "A", "Engineering", "Caretaker Alen", "Eastern Plaguelands" },
    { "Green Lens", 1, "A", "Engineering", "Kum'isha the Collector", "Blasted Lands" },
    { "Lifelike Mechanical Toad", 1, "A", "Engineering", "Ugkragg", "Burning Steppes" },
    { "Masterwork Target Dummy", 1, "A", "Engineering", "Rayan Dawnrisen", "Azshara" },
    { "Sniper Scope", 1, "A", "Engineering", "Suspicious Adventurer", "Western Plaguelands" },
    { "Tranquil Mechanical Yeti", 1, "A", "Engineering", "", "" },
    { "Truesilver Transformer", 1, "A", "Engineering", "Khur Hornstriker", "Silithus" },
    { "Barbaric Gloves", 1, "J", "Leatherworking", "Goblin Pit Boss", "Thousand Needles" },
    { "Dark Leather Shoulders", 1, "J", "Leatherworking", "Narkk", "Stranglethorn Vale" },
    { "Dark Leather Tunic", 1, "J", "Leatherworking", "Kzixx", "Duskwood" },
    { "Fine Leather Pants", 1, "J", "Leatherworking", "Alyce", "Arathi Highlands" },
    { "Heavy Leather Ball", 1, "J", "Leatherworking", "Sos'mol", "Alterac Mountains" },
    { "Heavy Quiver", 1, "J", "Leatherworking", "Ziz Fizziks", "Stonetalon Mountains" },
    { "Herbalist's Gloves", 1, "J", "Leatherworking", "Murache", "Ashenvale" },
    { "Pilferer's Gloves", 1, "J", "Leatherworking", "Kris Legace", "Hillsbrad Foothills" },
    { "Red Whelp Gloves", 1, "J", "Leatherworking", "Kixxle", "Wetlands" },
    { "Big Voodoo Mask", 1, "E", "Leatherworking", "Mukomonji", "Swamp of Sorrows" },
    { "Big Voodoo Robe", 1, "E", "Leatherworking", "Yeh'kinya", "Tanaris" },
    { "Comfortable Leather Hat", 1, "E", "Leatherworking", "Garek", "Badlands" },
    { "Dusky Bracers", 1, "E", "Leatherworking", "The Ravenous", "Dustwallow Marsh" },
    { "Guardian Cloak", 1, "E", "Leatherworking", "Azore Aldamort", "Desolace" },
    { "Nightscape Shoulders", 1, "E", "Leatherworking", "Evonice Sootsmoker", "Searing Gorge" },
    { "Quickdraw Quiver", 1, "E", "Leatherworking", "Narianna", "Moonglade" },
    { "Swift Boots", 1, "E", "Leatherworking", "Spek", "Riverglades" },
    { "Thick Leather Ammo Pouch", 1, "E", "Leatherworking", "Nergal", "Un'Goro Crater" },
    { "Turtle Scale Breastplate", 1, "E", "Leatherworking", "Juo", "The Hinterlands" },
    { "Wild Leather Helmet", 1, "E", "Leatherworking", "Ivy Leafrunner", "Felwood" },
    { "Wild Leather Shoulders", 1, "E", "Leatherworking", "Scout Raroul", "Feralas" },
    { "Chimeric Vest", 1, "A", "Leatherworking", "Earthcaller Franzahl", "Winterspring" },
    { "Frostsaber Boots", 1, "A", "Leatherworking", "Blixxrak", "Winterspring" },
    { "Heavy Scorpid Helm", 1, "A", "Leatherworking", "", "" },
    { "Runic Leather Bracers", 1, "A", "Leatherworking", "Fallen Adventurer", "Western Plaguelands" },
    { "Runic Leather Headband", 1, "A", "Leatherworking", "Hastings", "Deadwind Pass" },
    { "Volcanic Breastplate", 1, "A", "Leatherworking", "", "" },
    { "Wicked Leather Bracers", 1, "A", "Leatherworking", "Quartermaster Miranda Breechlock", "Eastern Plaguelands" },
    { "Wicked Leather Pants", 1, "A", "Leatherworking", "", "" },
    { "Azure Silk Hood", 1, "J", "Tailoring", "Cowardly Peon", "Ashenvale" },
    { "Blue Overalls", 1, "J", "Tailoring", "Alyce", "Arathi Highlands" },
    { "Colorful Kilt", 1, "J", "Tailoring", "Hekshi", "Stranglethorn Vale" },
    { "Greater Adept's Robe", 1, "J", "Tailoring", "Magus Tirth", "Thousand Needles" },
    { "Lesser Wizard's Robe", 1, "J", "Tailoring", "Alan Sneeks", "Alterac Mountains" },
    { "Phoenix Pants", 1, "J", "Tailoring", "Bath'rah the Windwatcher", "Alterac Mountains" },
    { "Red Woolen Boots", 1, "J", "Tailoring", "Ziz Fizziks", "Stonetalon Mountains" },
    { "Small Silk Pack", 1, "J", "Tailoring", "Kzixx", "Duskwood" },
    { "Spider Silk Slippers", 1, "J", "Tailoring", "Kixxle", "Wetlands" },
    { "Black Mageweave Vest", 1, "E", "Tailoring", "Spek", "Riverglades" },
    { "Cindercloth Robe", 1, "E", "Tailoring", "Atal'ai Exile", "The Hinterlands" },
    { "Crimson Silk Robe", 1, "E", "Tailoring", "Tabetha", "Dustwallow Marsh" },
    { "Earthen Silk Belt", 1, "E", "Tailoring", "Petra Grossen", "Un'Goro Crater" },
    { "Enchanted Mageweave Pouch", 1, "E", "Tailoring", "Impsy", "Felwood" },
    { "Mageweave Bag", 1, "E", "Tailoring", "Rigglefuzz", "Badlands" },
    { "Orange Martial Shirt", 1, "E", "Tailoring", "Bullets Bigblast", "Swamp of Sorrows" },
    { "Red Mageweave Pants", 1, "E", "Tailoring", "Lookout Captain Lolo Longstriker", "Searing Gorge" },
    { "Shadoweave Gloves", 1, "E", "Tailoring", "Willow", "Desolace" },
    { "Shadoweave Robe", 1, "E", "Tailoring", "Eridan Bluewind", "Felwood" },
    { "Star Belt", 1, "E", "Tailoring", "Mylentha Riverbend", "Moonglade" },
    { "White Bandit Mask", 1, "E", "Tailoring", "Vizzklick", "Tanaris" },
    { "Cenarion Herb Bag", 1, "A", "Tailoring", "", "" },
    { "Felcloth Boots", 1, "A", "Tailoring", "Egan", "Eastern Plaguelands" },
    { "Ghostweave Vest", 1, "A", "Tailoring", "", "" },
    { "Gordok Ogre Suit", 1, "A", "Tailoring", "", "" },
    { "Runecloth Bag", 1, "A", "Tailoring", "Kum'isha the Collector", "Blasted Lands" },
    { "Runecloth Boots", 1, "A", "Tailoring", "Gorzeeki Wildeyes", "Burning Steppes" },
    { "Shadoweave Mask", 1, "A", "Tailoring", "Hermit Ortell", "Silithus" },
    { "Soul Pouch", 1, "A", "Tailoring", "Zelizax", "Winterspring" },
    { "Tuxedo Jacket", 1, "A", "Tailoring", "Hastings", "Deadwind Pass" },
    { "Wizardweave Turban", 1, "A", "Tailoring", "Joy Ar'nareth", "Azshara" },
}

local ZONES, BYZONE = {}, {}
for _, w in ipairs(WRITS) do
    local z = w[6] ~= "" and w[6] or UNKNOWN
    if not BYZONE[z] then BYZONE[z] = {} ZONES[#ZONES + 1] = z end
    table.insert(BYZONE[z], w)
end
table.sort(ZONES, function(a, b)
    if a == UNKNOWN or b == UNKNOWN then return b == UNKNOWN and a ~= UNKNOWN end
    return a < b
end)

local function T() return db.treasurer end
local function Picked() return T().writZones end

-- what's in your bags, by item name
local function BagByName()
    local out = {}
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count = SlotInfo(bag, slot)
            local name = id and GII(id)
            if name then out[name] = (out[name] or 0) + (count or 1) end
        end
    end
    return out
end

-- Writs you've turned in. Since Dec 8 2026 each writ can be done once per character. The game knows which quests
-- you've finished, so we learn each writ's quest id (from the quests you've completed, accept or turn in) and ask
-- C_QuestLog.IsQuestFlaggedCompleted - that also catches writs you did before UglyUI started tracking them.
local function CharKey() return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "") end
local function DoneSet()
    T().writDone = T().writDone or {}
    local k = CharKey()
    T().writDone[k] = T().writDone[k] or {}
    return T().writDone[k]
end
local function QuestIds() T().writQuest = T().writQuest or {} return T().writQuest end
local function FlaggedDone(qid)
    if not qid then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
        if ok then return v == true end
    end
    if IsQuestFlaggedCompleted then local ok, v = pcall(IsQuestFlaggedCompleted, qid) return ok and v == true end
    return false
end
local function WritDone(name)
    local set = DoneSet()
    if set[name] then return true end
    if FlaggedDone(QuestIds()[name]) then set[name] = true return true end
    return false
end
-- "Craftsman's Writ: Elixir of Defense" (or "Craftsman's Writ - ...") -> "Elixir of Defense"
local function WritItemFromTitle(title)
    if type(title) ~= "string" then return end
    return title:match("^Craftsman's Writ:%s*(.+)$") or title:match("^Craftsman's Writ %-%s*(.+)$")
end
local function Learn(qid, title)
    local item = WritItemFromTitle(title)
    if not (item and qid) then return end
    QuestIds()[item] = qid
    return item
end
local function TitleOf(qid)
    local t = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
    if (not t or t == "") and QuestUtils_GetQuestName then t = QuestUtils_GetQuestName(qid) end
    return t ~= "" and t or nil
end

-- the first look: go through every quest this character has completed and pick out the writs (titles the game
-- hasn't loaded yet are asked for, a few at a time). Once per session.
local histScan = { started = false, queue = {}, i = 0, waiting = {} }
local function CompletedIds()
    local out = {}
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ok, ids = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok and type(ids) == "table" then for _, id in ipairs(ids) do out[#out + 1] = id end return out end
    end
    if GetQuestsCompleted then
        local ok, t = pcall(GetQuestsCompleted)
        if ok and type(t) == "table" then for id, v in pairs(t) do if v then out[#out + 1] = id end end end
    end
    return out
end
local function HistoryCheck(qid)
    local item = Learn(qid, TitleOf(qid))
    if item then DoneSet()[item] = true return true end
end
local histTick = CreateFrame("Frame")
histTick:Hide()
histTick:SetScript("OnUpdate", function(self)
    if not db then return end
    local found = false
    for _ = 1, 25 do
        histScan.i = histScan.i + 1
        local qid = histScan.queue[histScan.i]
        if not qid then self:Hide() if P:IsShown() and P.mode == "writs" then RefreshPanel() end return end
        if TitleOf(qid) then
            if HistoryCheck(qid) then found = true end
        elseif C_QuestLog and C_QuestLog.RequestLoadQuestByID then
            histScan.waiting[qid] = true
            pcall(C_QuestLog.RequestLoadQuestByID, qid)
        end
    end
    if found and P:IsShown() and P.mode == "writs" then RefreshPanel() end
end)
local function StartHistory()
    if histScan.started or not db then return end
    histScan.started = true
    -- known writ quests first: a quick yes/no each
    for item, qid in pairs(QuestIds()) do if FlaggedDone(qid) then DoneSet()[item] = true end end
    histScan.queue, histScan.i = CompletedIds(), 0
    if #histScan.queue > 0 then histTick:Show() end
end

local questEv = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_DATA_LOAD_RESULT", "PLAYER_ENTERING_WORLD" }) do pcall(questEv.RegisterEvent, questEv, e) end
questEv:SetScript("OnEvent", function(_, event, a1, a2)
    if not db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(15, function() ns.Guard("Treasurer", StartHistory) end)
    elseif event == "QUEST_TURNED_IN" then
        local item = Learn(a1, TitleOf(a1))
        if item then DoneSet()[item] = true if P:IsShown() and P.mode == "writs" then RefreshPanel() end end
    elseif event == "QUEST_ACCEPTED" then
        local qid = a2 or a1   -- (questLogIndex, questID) on older clients, (questID) on newer
        if type(qid) == "number" then Learn(qid, TitleOf(qid)) end
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        if histScan.waiting[a1] then
            histScan.waiting[a1] = nil
            if a2 and HistoryCheck(a1) and P:IsShown() and P.mode == "writs" then RefreshPanel() end
        end
    end
end)

-- what one writ costs: the writ (free if it's in your bags) + the items it asks for (minus what you have)
local function Cost(w, have)
    local wn = WRIT_PREFIX .. w[1]
    local wp, ip = T().writPrices[wn], T().writPrices[w[1]]
    local haveWrit = (have[wn] or 0) > 0
    local need = math.max(0, w[2] - (have[w[1]] or 0))
    local wc = haveWrit and 0 or (wp and wp.p)
    local ic = need == 0 and 0 or (ip and ip.p and ip.p * need)
    local c = { w = w, writName = wn, wp = wp, ip = ip, haveWrit = haveWrit, need = need, have = have[w[1]] or 0,
                wc = wc, ic = ic, rep = REP[w[3]] or 0, zone = w[6] ~= "" and w[6] or UNKNOWN }
    c.pouch = Pouch(w[3])
    c.done = WritDone(w[1])
    if wc and ic then c.total = wc + ic c.per = c.total / math.max(1, c.rep) c.profit = c.pouch - c.total end
    return c
end

-- one zone: how many writs, how many priced, all of them bought for how much, gold per rep
local function ZoneSum(z, have)
    local s = { zone = z, n = 0, priced = 0, sum = 0, rep = 0, scanned = false, cheapest = nil }
    for _, w in ipairs(BYZONE[z]) do
        local c = Cost(w, have)
        s.n = s.n + 1
        if c.done then s.done = (s.done or 0) + 1 end
        if c.wp or c.ip then s.scanned = true end
        if c.total and not c.done then
            s.priced, s.sum, s.rep = s.priced + 1, s.sum + c.total, s.rep + c.rep
            if not s.cheapest or c.total < s.cheapest.total then s.cheapest = c end
        end
    end
    if s.rep > 0 then s.per = s.sum / s.rep end
    return s
end

local function SelectedZones()
    local out = {}
    for _, z in ipairs(ZONES) do if Picked()[z] then out[#out + 1] = z end end
    return out
end

local function ZoneList(have)
    local out, best = {}, nil
    for _, z in ipairs(ZONES) do
        local s = ZoneSum(z, have)
        s.picked = Picked()[z] and true or false
        if s.per and (not best or s.per < best.per) then best = s end
        out[#out + 1] = s
    end
    if best then best.best = true end
    return out
end

local function ItemList(have)
    local zones = writ.only and { writ.only } or SelectedZones()
    if #zones == 0 then   -- nothing picked: everything that has a price
        for _, z in ipairs(ZONES) do if ZoneSum(z, have).scanned then zones[#zones + 1] = z end end
    end
    local out = {}
    for _, z in ipairs(zones) do for _, w in ipairs(BYZONE[z]) do out[#out + 1] = Cost(w, have) end end
    local key = T().writSort or "profit"
    local function v(c)
        if key == "item" then return c.ic end
        if key == "rep" then return c.per end
        if key == "profit" then return c.profit and -c.profit end   -- biggest profit first
        return c.total
    end
    table.sort(out, function(a, b)
        if a.done ~= b.done then return not a.done end   -- ones you've already turned in go to the bottom
        local va, vb = v(a), v(b)
        if (va ~= nil) ~= (vb ~= nil) then return va ~= nil end
        if va and vb and va ~= vb then return va < vb end
        local pa, pb = (a.wc and 1 or 0) + (a.ic and 1 or 0), (b.wc and 1 or 0) + (b.ic and 1 or 0)
        if pa ~= pb then return pa > pb end
        return a.w[1] < b.w[1]
    end)
    return out, zones
end

---------------------------------------------------------------------------
-- searching
---------------------------------------------------------------------------
local Step

local function Sorts()
    return { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
end

local function Done(why)
    writ.running, writ.sent, writ.paused = false, nil, false
    if why then Status(why) RefreshPanel() return end
    local have, best = BagByName(), nil
    for _, z in ipairs(SelectedZones()) do
        local s = ZoneSum(z, have)
        if s.per and (not best or s.per < best.per) then best = s end
    end
    writ.view = "items"
    writ.offset = 0
    if best then
        Status(("Done. Cheapest zone: %s - %d writ%s for %s, %d rep (%s per 100 rep). Click a writ to find its item in the Buy tab."):format(
            best.zone, best.priced, best.priced == 1 and "" or "s", Money(best.sum), best.rep, Money(best.per * 100)))
    else
        Status("Done - nothing for those zones is on the auction house right now.")
    end
    RefreshPanel()
end

local function Record(want, found)
    local rec = found or { none = true }
    rec.t = Now()
    T().writPrices[want] = rec
    if found then Remember(found.id, found.p) end
end

local function FromResults(results)
    local want = writ.queue[writ.qi]
    if not want or writ.answered == writ.qi then return end
    local wl = want:lower()
    local found, unloaded
    for _, r in ipairs(results or {}) do
        local id = r.itemKey and r.itemKey.itemID
        local name = id and GII(id)
        if not name and id then
            unloaded = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        elseif name and name:lower() == wl and r.minPrice and r.minPrice > 0 then
            if not found or r.minPrice < found.p then found = { id = id, p = r.minPrice, q = r.totalQuantity or 0 } end
        end
    end
    if not found and unloaded and writ.retried ~= writ.qi then
        -- the game is still loading some of those items: look at the same results again in a moment
        writ.retried = writ.qi
        local qi = writ.qi
        C_Timer.After(1, function()
            if writ.running and writ.qi == qi then
                local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
                FromResults(ok and all or {})
            end
        end)
        return
    end
    writ.answered, writ.sent = writ.qi, nil
    Record(want, found)
    C_Timer.After(STEP, function() if writ.running and not writ.paused then Step() end end)
end

Step = function()
    if not writ.running then return end
    writ.qi = writ.qi + 1
    local want = writ.queue[writ.qi]
    if not want then Done() return end
    Status(("Pricing writs: %s (%d of %d)"):format(want, writ.qi, #writ.queue))
    writ.sent = GetTime()
    local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, { searchString = want, sorts = Sorts(), filters = {}, itemClassFilters = {} })
    if not ok then ns.LogError("Treasurer", "writs: " .. tostring(err)) end
    RefreshPanel()
end

WritResults = function(event)
    if not writ.running or writ.paused or event ~= "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then return end
    local ok, all = pcall(C_AuctionHouse.GetBrowseResults)
    FromResults(ok and all or {})
end

-- the AH said slow down: wait, then send the same search again
PauseWrits = function(seconds, why)
    if not writ.running or writ.paused then return end
    writ.paused, writ.sent = true, nil
    Status(("The auction house asked to slow down (%s) - continuing in %ds."):format(why, seconds))
    C_Timer.After(seconds, function()
        writ.paused = false
        if not writ.running then return end
        writ.qi = writ.qi - 1
        Step()
    end)
end

-- nothing listed sometimes answers with silence: after 12 seconds count it as none listed and go on
local writWatch = CreateFrame("Frame")
writWatch:SetScript("OnUpdate", function()
    if writ.running and writ.sent and not writ.paused and GetTime() - writ.sent > 12 then
        writ.sent = nil
        writ.answered = writ.qi
        local want = writ.queue[writ.qi]
        if want then Record(want, nil) end
        Step()
    end
end)

StartWrits = function()
    if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then ns.P("the writ scanner needs the newer auction house.") return end
    if writ.running then Done("Stopped - prices found so far are kept. Click Scan to carry on.") return end
    if scan.running then ns.P("finish the bag scan first.") return end
    if barg.running then ns.P("stop the vendor trash bargain search first.") return end
    if crate.running then ns.P("stop the Favor crate search first.") return end
    if outl.running then ns.P("stop the outlier search first.") return end
    if PostWait() > 0 then ns.P("the auction house needs a moment - try again when the countdown ends.") return end
    P.mode = "writs"
    local zones = SelectedZones()
    if #zones == 0 then
        writ.view = "zones"
        Status("Click the zones you'd turn writs in at (as many as you like), then Scan.")
        RefreshPanel()
        return
    end
    local force, seen = IsShiftKeyDown(), {}
    writ.queue = {}
    local function add(name)
        if seen[name] then return end
        seen[name] = true
        local rec = T().writPrices[name]
        if force or not rec or Now() - (rec.t or 0) > FRESH then writ.queue[#writ.queue + 1] = name end
    end
    for _, z in ipairs(zones) do
        -- writs this character already turned in can't be done again: don't spend searches on them
        for _, w in ipairs(BYZONE[z]) do if not WritDone(w[1]) then add(WRIT_PREFIX .. w[1]) add(w[1]) end end
    end
    if #writ.queue == 0 then
        writ.view = "items"
        Status("Every price for those zones is from the last hour (writs you've done are skipped). Shift-click Scan to look them all up again.")
        RefreshPanel()
        return
    end
    writ.running, writ.paused, writ.qi, writ.answered, writ.retried = true, false, 0, nil, nil
    writ.view, writ.offset = "items", 0
    Step()
end

---------------------------------------------------------------------------
-- the list
---------------------------------------------------------------------------
local function Price(rec, n)
    if not rec then return "|cff888888not scanned|r" end
    if rec.none then return "|cff888888none listed|r" end
    return Money(rec.p * (n or 1))
end

local function ItemIcon(c)
    local id = (c.ip and c.ip.id) or (c.wp and c.wp.id)
    local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
    return icon or "Interface\\Icons\\INV_Scroll_03"
end

local function SearchBuy(name)
    if ns.TreasurerTabHide then ns.TreasurerTabHide() end
    local f = AuctionHouseFrame
    local bar = f and f.SearchBar
    if bar and bar.SetSearchText and bar.StartSearch then
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy) end
        pcall(bar.SetSearchText, bar, name)
        pcall(bar.StartSearch, bar)
    else
        ns.P("search for " .. name .. " in the Buy tab.")
    end
end

local function WritTip(row, c)
    local w = c.w
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(WRIT_PREFIX .. w[1], 1, 0.82, 0)
    if c.done then GameTooltip:AddLine("You've already turned this one in on this character - each writ only counts once. Sell it instead.", 1, 0.4, 0.4, true) end
    GameTooltip:AddLine(("%s %s - +%d reputation with your trade company"):format(TIER[w[3]] or "", w[4], c.rep), 1, 1, 1, true)
    if w[5] ~= "" then
        GameTooltip:AddDoubleLine("Turn in to", ("%s, %s"):format(w[5], w[6]), 0.7, 0.7, 0.7, 1, 1, 1)
    else
        GameTooltip:AddLine("Nobody has found this customer yet - accepting the writ marks them on your map.", 1, 0.5, 0.3, true)
    end
    GameTooltip:AddLine(" ")
    if c.haveWrit then
        GameTooltip:AddDoubleLine("Writ", "in your bags", 1, 1, 1, 0.4, 0.8, 1)
    else
        GameTooltip:AddDoubleLine("Writ", Price(c.wp) .. (c.wp and c.wp.q and c.wp.q > 0 and (" |cff888888(%d up)|r"):format(c.wp.q) or ""), 1, 1, 1, 1, 1, 1)
    end
    local itemLabel = w[2] > 1 and ("%d %s"):format(w[2], w[1]) or w[1]
    if c.need == 0 then
        GameTooltip:AddDoubleLine(itemLabel, "in your bags", 1, 1, 1, 0.4, 0.8, 1)
    else
        GameTooltip:AddDoubleLine(itemLabel .. (c.have > 0 and (" (you have %d)"):format(c.have) or ""),
            Price(c.ip, c.need) .. (c.ip and c.ip.q and c.ip.q > 0 and (" |cff888888(%d up)|r"):format(c.ip.q) or ""), 1, 1, 1, 1, 1, 1)
    end
    if c.total then
        GameTooltip:AddDoubleLine("Total cost", Money(c.total), 0.2, 1, 0.2, 0.2, 1, 0.2)
        GameTooltip:AddDoubleLine("Per 100 rep", Money(c.per * 100), 0.2, 1, 0.2, 0.2, 1, 0.2)
    end
    GameTooltip:AddDoubleLine("Coin Pouch (estimate)", "~" .. Money(c.pouch), 1, 1, 1, 1, 0.82, 0)
    if c.profit then
        GameTooltip:AddDoubleLine("Profit (estimate)", (c.profit >= 0 and "|cff33ff33+" or "|cffff5555-") .. Money(math.abs(c.profit)) .. "|r", 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine("The pouch's gold varies; set your own estimates on /ugly > Gold & auctions.", 0.6, 0.6, 0.6, true)
    if c.need > 1 then GameTooltip:AddLine("Estimate from the cheapest listing - buying that many can cost a bit more.", 0.6, 0.6, 0.6, true) end
    local age = math.max(c.wp and c.wp.t or 0, c.ip and c.ip.t or 0)
    if age > 0 then GameTooltip:AddLine(("Prices from %s."):format(Now() - age < 3600 and "the last hour" or (math.floor((Now() - age) / 3600) .. "h ago")), 0.6, 0.6, 0.6) end
    GameTooltip:AddLine("Each writ can be turned in once per character.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Click: find the item in the Buy tab.  Shift-click: find the writ.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function WritClick(c, shift)
    if shift then
        SearchBuy(c.writName)
        ns.P(("%s - %s."):format(c.writName, c.haveWrit and "you already have one" or (c.wc and ("cheapest " .. Money(c.wc)) or "not priced")))
    else
        SearchBuy(c.w[1])
        ns.P(("%s%s for the %s writ (%s, %s) - %s."):format(c.need > 1 and (c.need .. " ") or "", c.w[1], TIER[c.w[3]] or "",
            c.w[5] ~= "" and c.w[5] or "customer unknown", c.zone, c.ic and Money(c.ic) or "not priced"))
    end
end

local function ZoneTip(row, s)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(s.zone, 1, 0.82, 0)
    local have, npcs, seenNpc = BagByName(), {}, {}
    for _, w in ipairs(BYZONE[s.zone]) do
        local c = Cost(w, have)
        GameTooltip:AddDoubleLine(("%s |cff888888(%s)|r"):format(w[1], TIER[w[3]] or ""),
            c.total and Money(c.total) or ((c.wp or c.ip) and "|cff888888not all listed|r" or "|cff888888not scanned|r"), 1, 1, 1, 1, 1, 1)
        if w[5] ~= "" and not seenNpc[w[5]] then seenNpc[w[5]] = true npcs[#npcs + 1] = w[5] end
    end
    if #npcs > 0 then GameTooltip:AddLine("Customers: " .. table.concat(npcs, ", "), 0.7, 0.7, 0.7, true) end
    if s.per then GameTooltip:AddLine(("All %d priced: %s for %d rep (%s per 100 rep)."):format(s.priced, Money(s.sum), s.rep, Money(s.per * 100)), 0.2, 1, 0.2, true) end
    GameTooltip:AddLine("Click: pick or unpick this zone.  Shift-click: show just its writs.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function ZoneClick(s, shift)
    if shift then
        writ.only, writ.view, writ.offset = s.zone, "items", 0
    else
        Picked()[s.zone] = not Picked()[s.zone] or nil
    end
    RefreshPanel()
end

WritRows = function()
    MAX_ROWS = MaxRows()
    for i = MAX_ROWS + 1, #rows do rows[i]:Hide() end
    local nameW = math.max(120, (P:GetWidth() or 330) - 250)
    local have = BagByName()
    local items = writ.view == "items"
    local list, zones
    if items then list, zones = ItemList(have) else list = ZoneList(have) end
    writ.offset = math.max(0, math.min(writ.offset or 0, #list - MAX_ROWS))
    for i = 1, MAX_ROWS do
        local x = list[i + writ.offset]
        local row = Row(i)
        row.e, row.bargain, row.crate, row.outlier = nil, nil, nil, nil
        row.writ, row.wzone = items and x or nil, (not items) and x or nil
        row.name:SetWidth(nameW)
        if x and items and x.done then
            row.icon:SetTexture(ItemIcon(x))
            row.icon:SetDesaturated(true)
            row.name:SetText(("|cff777777%s%s %s|r"):format(x.w[1], x.w[2] > 1 and (" x" .. x.w[2]) or "", x.zone))
            row.val:SetText("|cff777777already turned in|r")
            row.call:SetText("|cff777777done|r")
            row:Show()
        elseif x and items then
            row.icon:SetDesaturated(false)
            row.icon:SetTexture(ItemIcon(x))
            row.name:SetText(("%s%s |cff888888%s|r"):format(x.w[1], x.w[2] > 1 and (" x" .. x.w[2]) or "", x.zone))
            if x.total then
                -- cost (writ + item) and the pouch you get back
                row.val:SetText(("%s |cff888888cost, pouch|r ~%s"):format(Money(x.total), Money(x.pouch)))
                row.call:SetText(("%s%s|r |cffffd200%d|r"):format(x.profit >= 0 and "|cff33ff33+" or "|cffff5555-", Money(math.abs(x.profit)), x.rep))
            else
                local ic = x.need == 0 and "|cff66ccffhave|r" or (x.ic and Money(x.ic) or Price(x.ip))
                local wc = x.haveWrit and "|cff66ccffhave|r" or (x.wc and Money(x.wc) or Price(x.wp))
                row.val:SetText(ic .. " |cff888888+ writ|r " .. wc)
                row.call:SetText(("|cff888888pouch ~|r%s |cffffd200%d|r"):format(Money(x.pouch), x.rep))
            end
            row:Show()
        elseif x then
            row.icon:SetDesaturated(false)
            row.icon:SetTexture(x.picked and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\Buttons\\UI-CheckBox-Up")
            row.name:SetText(("%s%s |cff888888(%d%s)|r"):format(x.picked and "|cffffffff" or "|cffaaaaaa", x.zone, x.n,
                (x.done or 0) > 0 and (", " .. x.done .. " done") or "") .. "|r")
            if x.priced > 0 then
                row.val:SetText(("%s|cff888888 for %d of %d|r"):format(Money(x.sum), x.priced, x.n))
                row.call:SetText(("%s%s|r|cff888888/100 rep|r"):format(x.best and "|cff33ff33" or "|cffffffff", Money(x.per * 100)))
            else
                row.val:SetText(x.scanned and "|cff888888none listed|r" or "|cff888888not scanned|r")
                row.call:SetText("")
            end
            row:Show()
        else
            row:Hide()
        end
    end
    local more = #list - MAX_ROWS
    local scroll = more > 0 and ("  |cff888888(scroll for %d more)|r"):format(more) or ""
    if items then
        local sum, rep, priced, gain, good = 0, 0, 0, 0, 0
        local doneN = 0
        for _, c in ipairs(list) do
            if c.done then doneN = doneN + 1
            else
                if c.total then sum, rep, priced = sum + c.total, rep + c.rep, priced + 1 end
                if c.profit and c.profit > 0 then gain, good = gain + c.profit, good + 1 end
            end
        end
        local where = writ.only or (#zones == 1 and zones[1]) or (("%d zones"):format(#zones))
        P.total:SetText(#list == 0 and "Nothing scanned yet - pick zones (Zones button), then Scan."
            or (("%s: %d writs, %d priced - all of those for |cff33ff33%s|r, %d rep%s"):format(where, #list, priced, Money(sum), rep,
                rep > 0 and (" (%s per 100)"):format(Money(sum / rep * 100)) or "")
            .. (good > 0 and ("; %d make a profit, |cff33ff33+%s|r in all"):format(good, Money(gain)) or "")
            .. (doneN > 0 and (" |cff888888(%d already done, at the bottom)|r"):format(doneN) or "") .. scroll))
        local key = SORT_IDX[T().writSort] and T().writSort or "profit"
        postBtn.t:SetText(("Sorted by %s - click to sort by %s"):format(SORT_LABEL[key],
            SORT_LABEL[SORTS[(SORT_IDX[key] or 1) % #SORTS + 1]]))
        postBtn:SetScript("OnClick", function()
            local idx = SORT_IDX[T().writSort] or 1
            T().writSort = SORTS[idx % #SORTS + 1]
            writ.offset = 0
            RefreshPanel()
        end)
        postBtn:Enable() postBtn:SetAlpha(1)
    else
        local n = #SelectedZones()
        P.total:SetText(("%d zone%s picked. Green = least gold per rep of the zones priced so far.%s"):format(n, n == 1 and "" or "s", scroll))
        postBtn.t:SetText(n > 0 and ("Show the writs of the %d picked zone%s"):format(n, n == 1 and "" or "s") or "Click zones to pick them")
        postBtn:SetScript("OnClick", n > 0 and function() writ.only, writ.view, writ.offset = nil, "items", 0 RefreshPanel() end or nil)
        if n > 0 then postBtn:Enable() postBtn:SetAlpha(1) else postBtn:Disable() postBtn:SetAlpha(0.5) end
    end
    if writ.running then
        postBtn.t:SetText(("Scanning %d of %d... (click Stop to stop)"):format(writ.qi, #writ.queue))
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
    end
end

-- the view toggle (on the setting button) and the scan button
function P.WritView()
    writ.view = writ.view == "items" and "zones" or "items"
    if writ.view == "zones" then writ.only = nil end
    writ.offset = 0
    RefreshPanel()
end
function P.WritLabel(wide)
    if writ.running then return "Stop" end
    if P.mode ~= "writs" then return "Writs" end
    local n = #SelectedZones()
    if not wide then return n > 0 and "Scan" or "Pick" end   -- the narrow side panel
    return n > 0 and ("Scan %d zone%s"):format(n, n == 1 and "" or "s") or "Pick zones"
end

P.writBtn = SmallBtn(P, 90, 24, "Writs", function()
    if P.mode ~= "writs" and not writ.running then
        P.mode = "writs"
        if #SelectedZones() == 0 then writ.view = "zones" end
        Status(#SelectedZones() == 0 and "Click the zones you'd turn writs in at (as many as you like), then Scan." or "")
        RefreshPanel()
        return
    end
    StartWrits()
end, "Writ scanner: pick the zones you'd turn Craftsman's Writs in at, and it prices every writ whose customer is there - "
    .. "the writ and the item it asks for - cheapest first, so you can buy them cheap and compare zones. "
    .. "Searches slowly so the auction house doesn't lock you out. Click to scan, again to stop; Shift-click scans everything again.")
P.writBtn:SetPoint("LEFT", P.crateBtn, "RIGHT", 6, 0)   -- on the button row with Scan / Outliers / Crates
P:EnableMouseWheel(true)
P:SetScript("OnMouseWheel", function(_, delta)
    if P.mode ~= "writs" then return end
    writ.offset = math.max(0, (writ.offset or 0) - delta * 3)
    RefreshPanel()
end)
P.WritTip, P.WritClick, P.WritZoneTip, P.WritZoneClick = WritTip, WritClick, ZoneTip, ZoneClick
end

---------------------------------------------------------------------------
-- Craft mats: fresh prices for what your recipes use, for the "Cost to craft" line on tooltips.
-- The same slow one-by-one search as "Scan my bags", oldest prices first, so stopping early still helps.
---------------------------------------------------------------------------
do
local function StartMats(made, again)
    if not ns.CraftScanList then Status("Turn on the Crafting module in /ugly > Modules first.") return end
    if barg.running or crate.running or outl.running or writ.running then Status("Another scan is running. Let it finish, or stop it first.") return end
    local list, loading = ns.CraftScanList()
    if made then
        local more, l2 = ns.CraftScanList(true)
        local have = {}
        for _, e in ipairs(list) do have[e.id] = true end
        for _, e in ipairs(more) do if not have[e.id] then list[#list + 1] = e end end
        loading = loading + l2
    end
    if loading > 0 and not again then   -- names still on their way: give them a moment
        Status("Loading your recipes...")
        C_Timer.After(1.5, function() if P:IsShown() and not scan.running then ns.Guard("Treasurer", StartMats, made, true) end end)
        return
    end
    if #list == 0 and loading > 0 then Status("The game is still loading your materials. Try again in a few seconds.") return end
    if #list == 0 then Status("No recipes saved yet. Open each of your professions once, then try again.") return end
    local queue = {}
    for _, e in ipairs(list) do
        local pr = db.treasurer.prices[e.id]
        e.seen = math.max(pr and not ns.AHRough(e.id) and pr.t or 0, db.treasurer.empty[e.id] or 0)
        if Now() - e.seen > 6 * 3600 then queue[#queue + 1] = e end
    end
    if #queue == 0 then
        Status(made and "Prices for your materials and crafts are all from the last 6 hours."
            or "Your material prices are all from the last 6 hours. (Shift-click: also price what you can make.)")
        return
    end
    table.sort(queue, function(a, b) if a.seen ~= b.seen then return a.seen < b.seen end return a.name < b.name end)
    scan.queue, scan.i, scan.found, scan.running, scan.misses, scan.mats = queue, 0, 0, true, 0, true
    ScanNext()
end
P.matsBtn = SmallBtn(P, 90, 24, "Craft mats", function()
    if scan.running then scan.running = false Status("Scan stopped. The prices so far are saved.") RefreshPanel() return end
    P.mode = "bags"
    StartMats(IsShiftKeyDown() and true or false)
    RefreshPanel()
end, "Updates the prices of materials your recipes use, so item tooltips can show what things cost to craft. Oldest prices first; "
    .. "anything from the last 6 hours is skipped. It goes slowly so the auction house doesn't lock you out. Click again to stop. "
    .. "Shift-click: also price the things you can make. Open each profession once so it knows your recipes.")
P.matsBtn:SetPoint("LEFT", P.writBtn, "RIGHT", 6, 0)
end

local Tabs = {}   -- bag list tabs (below)
do
---------------------------------------------------------------------------
-- Bag list tabs: Gear (BoE), Cloth, Leather, Ore & Bars... so a long list is easy to go through
---------------------------------------------------------------------------
local BAG_TABS = {
    { "all", "All" }, { "gear", "Gear (BoE)" }, { "cloth", "Cloth" }, { "leather", "Leather" }, { "metal", "Ore & Bars" },
    { "herbs", "Herbs" }, { "cooking", "Cooking" }, { "elemental", "Elemental" }, { "enchant", "Enchanting" },
    { "parts", "Engineering" }, { "recipes", "Recipes" }, { "consum", "Consumables" }, { "other", "Other" },
}
-- Trade Goods subclasses (when the game fills them in; classic items are often just "Trade Goods")
local TRADE_SUB = { [1] = "parts", [2] = "parts", [3] = "parts", [5] = "cloth", [6] = "leather", [7] = "metal",
                    [8] = "cooking", [9] = "herbs", [10] = "elemental", [12] = "enchant" }
local HERBS = {}
for _, n in ipairs({ "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Stranglekelp", "Bruiseweed",
    "Wild Steelbloom", "Grave Moss", "Kingsblood", "Liferoot", "Fadeleaf", "Goldthorn", "Khadgar's Whisker", "Wintersbite",
    "Firebloom", "Purple Lotus", "Arthas' Tears", "Sungrass", "Blindweed", "Ghost Mushroom", "Gromsblood", "Golden Sansam",
    "Dreamfoil", "Mountain Silversage", "Plaguebloom", "Icecap", "Black Lotus", "Swiftthistle", "Wildvine" }) do HERBS[n] = true end

-- by name, for trade goods the game doesn't sort into a subclass
local function ByName(n)
    if HERBS[n] then return "herbs" end
    if n:find("Cloth") or n:find("Silk") or n:find("Wool") or n:find("Linen") or n:find("Mageweave") or n:find("Runecloth")
        or n:find("Felcloth") then return "cloth" end
    if n:find("Leather") or n:find("Hide") or n:find(" Scale") or n:find("Scales") then return "leather" end
    if n:find(" Ore$") or n:find(" Bar$") or n:find("Stone$") or n:find("Rough") or n:find("Coarse") or n:find("Heavy Stone")
        or n:find("Solid Stone") or n:find("Dense Stone") then return "metal" end
    if n:find("^Essence of") or n:find("^Elemental") or n:find("^Heart of") or n:find("^Breath of") or n:find("^Globe of")
        or n:find("^Core of") or n:find("Living Essence") or n:find("^Fiery Core") or n:find("Lava Core") then return "elemental" end
    if n:find("Dust$") or n:find("Magic Essence") or n:find("Astral Essence") or n:find("Mystic Essence") or n:find("Nether Essence")
        or n:find("Eternal Essence") or n:find("Shard$") then return "enchant" end
    if n:find("Meat") or n:find("Flesh") or n:find("Egg") or n:find("Wing") or n:find("Haunch") or n:find("Steak")
        or n:find("Chunk of") or n:find("Rib") or n:find("Claw") or n:find("Fillet") or n:find("Snapper") or n:find("Mackerel") then return "cooking" end
end

local function BagCat(e)
    if e.cat then return e.cat end
    local cls, sub
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if info then local _, _, _, _, _, c, s = info(e.id) cls, sub = c, s end
    if not cls then local _, _, _, _, _, _, _, _, _, _, _, c, s = GII(e.id) cls, sub = c, s end
    local c
    if cls == 2 or cls == 4 then c = "gear"
    elseif cls == 7 or cls == 5 then c = TRADE_SUB[sub or 0] or ByName(e.name or "") or "other"
    elseif cls == 9 then c = "recipes"
    elseif cls == 0 then c = "consum"
    else c = ByName(e.name or "") or "other" end
    e.cat = c
    return c
end

P.tabs = {}
local function TabBtn(i)
    local b = P.tabs[i]
    if b then return b end
    b = CreateFrame("Button", nil, P)
    b:SetHeight(18)
    b.bg = b:CreateTexture(nil, "BACKGROUND") b.bg:SetAllPoints()
    b.line = b:CreateTexture(nil, "ARTWORK") b.line:SetPoint("BOTTOMLEFT") b.line:SetPoint("BOTTOMRIGHT") b.line:SetHeight(2)
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") b.t:SetPoint("CENTER")
    local hl = b:CreateTexture(nil, "HIGHLIGHT") hl:SetAllPoints() hl:SetColorTexture(1, 1, 1, 0.12)
    b:SetScript("OnClick", function(self) db.treasurer.bagTab = self.key RefreshPanel() end)
    P.tabs[i] = b
    return b
end

local function HideTabs() for _, b in ipairs(P.tabs) do b:Hide() end end

-- rows start under the tabs (or right under the status line when there are none)
local function PlaceRows(top)
    for i, row in ipairs(rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 10, top - (i - 1) * 21)
        row:SetPoint("RIGHT", -10, 0)
    end
    P.rowTop = top
end

-- lays the tabs out for this list; returns the filtered list and how much room the tabs took
local function BagTabs(list)
    local counts = { all = #list }
    for _, e in ipairs(list) do local c = BagCat(e) counts[c] = (counts[c] or 0) + 1 end
    local sel = db.treasurer.bagTab or "all"
    if not counts[sel] or counts[sel] == 0 then sel = "all" end
    local r, g, bl = ns.BorderRGB()
    local x, y, n, maxW = 10, -78, 0, (P:GetWidth() or 330) - 10
    for _, t in ipairs(BAG_TABS) do
        local k = t[1]
        if (counts[k] or 0) > 0 and not (k == "all" and #list == 0) then
            n = n + 1
            local b = TabBtn(n)
            b.key = k
            b.t:SetText(("%s |cffaaaaaa%d|r"):format(t[2], counts[k]))
            local w = b.t:GetStringWidth() + 14
            b:SetWidth(w)
            if x + w > maxW and x > 10 then x, y = 10, y - 21 end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, y)
            x = x + w + 4
            local on = k == sel
            b.bg:SetColorTexture(r * (on and 0.45 or 0.18), g * (on and 0.45 or 0.18), bl * (on and 0.45 or 0.18), 1)
            b.line:SetColorTexture(r, g, bl, on and 1 or 0)
            b.t:SetTextColor(on and 1 or 0.8, on and 1 or 0.8, on and 1 or 0.8)
            b:Show()
        end
    end
    for i = n + 1, #P.tabs do P.tabs[i]:Hide() end
    if n <= 1 then HideTabs() return list, 0, sel end   -- just "All": no tabs needed
    local out = {}
    for _, e in ipairs(list) do if sel == "all" or e.cat == sel then out[#out + 1] = e end end
    return out, (-78 - y) + 22, sel
end
Tabs.Hide, Tabs.Place, Tabs.Build = HideTabs, PlaceRows, BagTabs
end

RefreshPanel = function()
    if not (db and P:IsShown()) then return end
    local r, g, b = ns.BorderRGB()
    P.edge:SetColorTexture(r, g, b, 0.95)
    for _, btn in ipairs({ scanBtn, durBtn, postBtn, bargBtn, P.crateBtn, P.outlBtn, P.writBtn, P.matsBtn }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
    for _, row in ipairs(rows) do row.writ, row.wzone = nil, nil if row.icon then row.icon:SetDesaturated(false) end end
    -- one row of buttons: full labels when docked in the AH window, short ones in the narrower side panel
    local wide = (P:GetWidth() or 0) >= 600
    local function Lbl(long, short) return wide and long or short end
    P.writBtn.t:SetText(P.WritLabel(wide))
    P.outlBtn.t:SetText(outl.running and "Stop" or (P.mode == "outliers" and (outl.done and Lbl("Back to my bags", "Back") or "Keep going") or "Outliers"))
    P.crateBtn.t:SetText(crate.running and "Stop" or (P.mode == "crates" and Lbl("Back to my bags", "Back")
        or (crate.done and Lbl("Crates (done)", "Crates") or Lbl("Favor crates", "Crates"))))
    scanBtn.t:SetText(scan.running and not scan.mats and "Stop scan" or Lbl("Scan my bags", "Scan bags"))
    P.matsBtn.t:SetText(scan.running and scan.mats and "Stop" or "Craft mats")
    if P.mode == "writs" then
        durBtn:SetWidth(Lbl(70, 62))
        durBtn.t:SetText(writ.view == "items" and "Zones" or "Writs")
    elseif P.mode == "crates" then
        durBtn:SetWidth(Lbl(70, 62))
        durBtn.t:SetText(db.treasurer.cratesAll and "All levels" or "My level")
    elseif P.mode == "outliers" then
        durBtn:SetWidth(Lbl(70, 62))
        durBtn.t:SetText("+" .. Money(db.treasurer.outlierMin or 5000) .. "+")
    elseif P.mode == "bargains" then
        durBtn:SetWidth(Lbl(70, 62))
        durBtn.t:SetText("+" .. Money(db.treasurer.bargainMin or 50) .. "+")
    else
        durBtn:SetWidth(44)
        durBtn.t:SetText(DUR[db.treasurer.duration or 2])
    end
    bargBtn.t:SetText(barg.running and "Stop" or (P.mode == "bargains" and (barg.done and Lbl("Back to my bags", "Back") or "Resume")
        or Lbl("Vendor trash bargains", "Vendor trash")))
    scanBtn:SetWidth(Lbl(100, 72))
    bargBtn:SetWidth(Lbl(136, 82))
    P.outlBtn:SetWidth(Lbl(100, 72))
    P.crateBtn:SetWidth(Lbl(100, 62))
    P.writBtn:SetWidth(Lbl(92, 60))
    P.matsBtn:SetWidth(Lbl(84, 68))

    if P.mode ~= "bags" and P.mode ~= nil then Tabs.Hide() Tabs.Place(-78) end
    if P.mode == "crates" then CrateRows() return end
    if P.mode == "outliers" then OutlierRows() return end
    if P.mode == "writs" then WritRows() return end
    if P.mode == "bargains" then
        local total = 0
        local shown = Shown()
        MAX_ROWS = MaxRows()
        for i = MAX_ROWS + 1, #rows do rows[i]:Hide() end
        for i = 1, MAX_ROWS do
            local b = shown[i]
            local row = Row(i)
            row.e, row.crate, row.outlier = nil, nil, nil
            row.bargain = b
            if b then
                row.icon:SetTexture(b.icon)
                row.name:SetText(b.name .. (" |cff888888(%d on AH)|r"):format(b.qty or 1))
                row.val:SetText("cheapest " .. Money(b.price))
                row.call:SetText("|cff33ff33+" .. Money(b.profit) .. " each|r")
                row:Show()
            else
                row:Hide()
            end
        end
        for _, b in ipairs(shown) do total = total + b.profit end
        local hidden = #barg.list - #shown
        P.total:SetText(#shown > 0 and ("%d bargain%s worth %s+ each - at least |cff33ff33%s|r if you buy the cheapest one of each%s"):format(
                #shown, #shown == 1 and "" or "s", Money(db.treasurer.bargainMin or 50), Money(total),
                hidden > 0 and ("  |cff888888(%d smaller ones hidden)|r"):format(hidden) or "")
            or (barg.running and "" or (#barg.list > 0 and ("No bargains worth %s+ each - Shift-click the %s button to lower it."):format(
                Money(db.treasurer.bargainMin or 50), Money(db.treasurer.bargainMin or 50)) or "No bargains right now.")))
        postBtn.t:SetText("Click a vendor trash bargain to find it in the Buy tab")
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
        return
    end
    MAX_ROWS = MaxRows()
    for i = 1, #rows do local row = rows[i] row.bargain, row.crate, row.outlier = nil, nil, nil if i > MAX_ROWS then row:Hide() end end
    local nameW = math.max(120, (P:GetWidth() or 330) - 250)
    for i = 1, MAX_ROWS do Row(i).name:SetWidth(nameW) end

    local list, tabRoom = Tabs.Build(SellableItems())
    Tabs.Place(-78 - tabRoom)
    if tabRoom > 0 then
        MAX_ROWS = math.max(4, MAX_ROWS - math.ceil(tabRoom / 21))
        for i = MAX_ROWS + 1, #rows do rows[i]:Hide() end
    end
    local ahSum, trySum, venSum, nxt = 0, 0, 0, nil
    local function better(a, b)   -- real listings first, then tries; more money first
        if (a.call == "auction") ~= (b.call == "auction") then return a.call == "auction" end
        return a.ahTotal > b.ahTotal
    end
    for _, e in ipairs(list) do
        Judge(e)
        if e.call == "auction" or e.call == "try" then
            if e.call == "auction" then ahSum = ahSum + e.ahTotal else trySum = trySum + e.ahTotal end
            if not posted[e.id] and (not nxt or better(e, nxt)) then nxt = e end
        elseif e.call ~= "keep" then
            venSum = venSum + e.vendorTotal
        end
    end
    -- auction-worthy first (most money first), then the rest
    local rank = { auction = 1, try = 2, none = 3, unscanned = 4, vendor = 5, buggy = 6, keep = 7 }
    table.sort(list, function(a, c)
        if rank[a.call] ~= rank[c.call] then return rank[a.call] < rank[c.call] end
        return math.max(a.ahTotal or 0, a.vendorTotal) > math.max(c.ahTotal or 0, c.vendorTotal)
    end)
    for i = 1, MAX_ROWS do
        local e = list[i]
        local row = Row(i)
        if e then
            row.e = e
            row.icon:SetTexture(select(10, GII(e.id)))
            row.name:SetText(("%s%s"):format(e.name, e.count > 1 and (" |cffaaaaaax" .. e.count .. "|r") or ""))
            local v = (e.call == "auction" or e.call == "try") and e.ahTotal or e.vendorTotal
            row.val:SetText(Money(v))
            row.call:SetText(posted[e.id] and "|cff66ccffposted|r" or (e.mine and "|cffbb99ff*|r " or "") .. (e.old and "|cffffb347scan again|r" or CALL[e.call]))
            row:Show()
        else
            row:Hide()
        end
    end
    local more = #list - MAX_ROWS
    P.total:SetText(("Auction: |cff33ff33%s|r%s   Vendor: %s%s"):format(Money(ahSum),
        trySum > 0 and ("   Trying: |cff66ccff%s|r"):format(Money(trySum)) or "", Money(venSum),
        more > 0 and ("   |cffaaaaaa(+%d more)|r"):format(more) or ""))
    local direct = Modern() and db.treasurer.sellTab == false
    local busy = direct and C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady()
    local wait = PostWait()
    if nxt and wait > 0 then
        postBtn.t:SetText(("Next post in %ds (keeps you under the AH's limit)"):format(math.ceil(wait)))
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
        cd:Show()
    elseif nxt and busy then
        postBtn.t:SetText("Auction house busy... (comes back by itself)")
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
    elseif nxt and scan.running then
        postBtn.t:SetText("Posting unlocks when the scan finishes")
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
    elseif nxt then
        local st = FreshStack(nxt)
        local verb = (Modern() and db.treasurer.sellTab ~= false) and "Load next" or "Post next"
        postBtn.t:SetText(("%s: %s x%d (%s each)"):format(verb, nxt.name, (Modern() and nxt.count) or (st and st.count) or nxt.count, Money(nxt.post)))
        postBtn:SetScript("OnClick", function() PostOne(nxt) end)
        postBtn:Enable() postBtn:SetAlpha(1)
    else
        postBtn.t:SetText(scan.found > 0 and "Nothing left worth auctioning" or "Scan first to see what's worth posting")
        postBtn:SetScript("OnClick", nil)
        postBtn:Disable() postBtn:SetAlpha(0.5)
    end
    if not scan.running and P.status:GetText() == "" then
        Status("Prices are shared by all your characters. The tags clear after a day, so scan again then.")
    end
end

P:SetScript("OnUpdate", function()
    local wait = PostWait()
    if wait > 0 then
        wasWaiting = true
        cd:Show()
        cd:SetValue(1 - wait / math.max(0.1, gapTotal))
        cd:SetStatusBarColor(wait > 15 and 1 or 1, wait > 15 and 0.35 or 0.82, 0.2)
        postBtn.t:SetText(("Next post in |cffffd200%.1fs|r%s"):format(wait,
            wait > 15 and " - the auction house said slow down" or " - keeps you under the AH's limit"))
    elseif wasWaiting then
        wasWaiting = false
        cd:Hide()
        ns.Guard("Treasurer", RefreshPanel)
    end
end)

local function AHFrame() return _G.AuctionHouseFrame or _G.AuctionFrame end

---------------------------------------------------------------------------
-- The auction house window: our theme on it, and the Treasurer as a tab inside it
---------------------------------------------------------------------------
local tab, skinned, hookedTabs
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Docked() return db.treasurer.dock ~= "side" and AuctionHouseFrame ~= nil end

local function BlizzTabs(f)
    local list = {}
    if type(f.Tabs) == "table" then for _, t in ipairs(f.Tabs) do if type(t) == "table" then list[#list + 1] = t end end end
    if #list == 0 then
        for _, n in ipairs({ "AuctionHouseFrameBuyTab", "AuctionHouseFrameSellTab", "AuctionHouseFrameAuctionsTab" }) do
            if _G[n] then list[#list + 1] = _G[n] end
        end
    end
    if #list == 0 then for i = 1, 4 do if _G["AuctionFrameTab" .. i] then list[#list + 1] = _G["AuctionFrameTab" .. i] end end end
    return list
end

-- tint every inner border (NineSlice) in your color, darken the inner backgrounds
local function Tint(frame, r, g, b, depth)
    if depth > 4 or type(frame) ~= "table" or not frame.GetChildren then return end
    local nine = frame.NineSlice
    if type(nine) == "table" and nine.GetRegions then
        for _, rg in ipairs({ nine:GetRegions() }) do if rg.SetVertexColor then rg:SetVertexColor(r, g, b) end end
    end
    local bgTex = frame.Background or frame.Bg
    if type(bgTex) == "table" and bgTex.SetVertexColor and bgTex.GetObjectType and bgTex:GetObjectType() == "Texture" then
        bgTex:SetVertexColor(0.28, 0.28, 0.33)
    end
    for _, c in ipairs({ frame:GetChildren() }) do Tint(c, r, g, b, depth + 1) end
end

local function StyleTab(t, active, r, g, b)
    if not t.uglyLine then
        t.uglyLine = t:CreateTexture(nil, "OVERLAY")
        t.uglyLine:SetPoint("TOPLEFT", 8, -2)
        t.uglyLine:SetPoint("TOPRIGHT", -8, -2)
        t.uglyLine:SetHeight(2)
        t.uglyBg = t:CreateTexture(nil, "BACKGROUND", nil, -8)
        t.uglyBg:SetPoint("TOPLEFT", 4, 0)
        t.uglyBg:SetPoint("BOTTOMRIGHT", -4, 4)
        t.uglyLine.ugly, t.uglyBg.ugly = true, true
    end
    for _, rg in ipairs({ t:GetRegions() }) do
        if rg:GetObjectType() == "Texture" and not rg.ugly then rg:SetAlpha(0) end
    end
    t.uglyLine:SetColorTexture(r, g, b, 1)
    t.uglyLine:SetShown(active)
    t.uglyBg:SetColorTexture(0.03, 0.03, 0.05, active and 0.97 or 0.85)
    local fs = t.Text
    if type(fs) ~= "table" then fs = t.GetFontString and t:GetFontString() end
    if type(fs) == "table" and fs.SetFont then
        fs:SetFont(font, 11, "OUTLINE")
        if active then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.6, 0.6, 0.65) end
    end
end

local function SkinAH(f)
    if not db.treasurer.skinAH then return end
    local r, g, b = ns.BorderRGB()
    if not skinned then
        skinned = {}
        skinned.glow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        skinned.glow:SetTexture(ns.SOFT)
        skinned.glow:SetBlendMode("ADD")
        skinned.glow:SetPoint("TOPLEFT", -40, 40)
        skinned.glow:SetPoint("BOTTOMRIGHT", 40, -40)
        skinned.edge = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        skinned.edge:SetAllPoints()
        skinned.bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
        skinned.bg:SetPoint("TOPLEFT", 2, -2)
        skinned.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        skinned.head = f:CreateTexture(nil, "BACKGROUND", nil, -5)
        skinned.head:SetPoint("TOPLEFT", 2, -2)
        skinned.head:SetPoint("TOPRIGHT", -2, -2)
        skinned.head:SetHeight(22)
        skinned.line = f:CreateTexture(nil, "BACKGROUND", nil, -4)
        skinned.line:SetPoint("TOPLEFT", skinned.head, "BOTTOMLEFT")
        skinned.line:SetPoint("TOPRIGHT", skinned.head, "BOTTOMRIGHT")
        skinned.line:SetHeight(1)
        for _, t in pairs(skinned) do t.ugly = true end
        -- Blizzard's own frame art
        for _, k in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "PortraitContainer" }) do
            local o = f[k]
            if type(o) == "table" and o.SetAlpha then o:SetAlpha(0) end
        end
        if type(f.TitleContainer) == "table" and f.TitleContainer.GetRegions then
            for _, rg in ipairs({ f.TitleContainer:GetRegions() }) do if rg:GetObjectType() == "Texture" then rg:SetAlpha(0) end end
        end
        for _, rg in ipairs({ f:GetRegions() }) do
            if rg:GetObjectType() == "Texture" and not rg.ugly and rg:GetDrawLayer() ~= "OVERLAY" then rg:SetAlpha(0) end
        end
    end
    skinned.glow:SetVertexColor(r, g, b, 0.15)
    skinned.edge:SetColorTexture(r, g, b, 0.9)
    skinned.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    skinned.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    skinned.line:SetColorTexture(r, g, b, 0.9)
    for _, c in ipairs({ f:GetChildren() }) do if c ~= P then Tint(c, r * 0.8, g * 0.8, b * 0.8, 1) end end
end

local function StyleTabs()
    local f = AHFrame()
    if not f then return end
    local r, g, b = ns.BorderRGB()
    local ours = P:IsShown() and Docked()
    local sel = (not ours) and PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(f)
    if db.treasurer.skinAH then
        for i, t in ipairs(BlizzTabs(f)) do StyleTab(t, sel == i, r, g, b) end
    end
    -- Blizzard disables its "current" tab; while Treasurer covers the window that tab (usually Buy)
    -- has to be clickable again to switch back
    if ours then
        for _, t in ipairs(BlizzTabs(f)) do if t.Enable and not t:IsEnabled() then t:Enable() end end
    end
    if tab then
        tab.bg:SetColorTexture(0.03, 0.03, 0.05, ours and 0.97 or 0.85)
        tab.line:SetColorTexture(r, g, b, 1)
        tab.line:SetShown(ours)
        tab.text:SetTextColor(ours and 1 or 0.75, ours and 0.85 or 0.75, ours and 0.3 or 0.7)
    end
end

local function PlacePanel()
    local f = AHFrame()
    P:ClearAllPoints()
    if Docked() then
        -- fills the window under its title bar, over Buy / Sell / Auctions
        P:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -24)
        P:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
        P:SetFrameLevel(f:GetFrameLevel() + 300)
    else
        P:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 0)
        P:SetSize(536, 420)   -- wide enough for the scanner buttons on one row
    end
end

local function OpenTreasurer()
    PlacePanel()
    P.mode = P.mode or "bags"
    P:Show()
    RefreshPanel()
    StyleTabs()
end

function ns.TreasurerTabHide()
    if Docked() and P:IsShown() then P:Hide() StyleTabs() end
end

local function BuildTab(f)
    if tab or not Docked() then return end
    local list = BlizzTabs(f)
    local last = list[#list]
    if not last then return end
    tab = CreateFrame("Button", "UglyUITreasurerTab", f)
    tab:SetSize(118, 32)
    tab:SetPoint("TOPLEFT", last, "TOPRIGHT", 4, 0)
    tab.bg = tab:CreateTexture(nil, "BACKGROUND")
    tab.bg:SetPoint("TOPLEFT", 4, 0)
    tab.bg:SetPoint("BOTTOMRIGHT", -4, 4)
    tab.line = tab:CreateTexture(nil, "OVERLAY")
    tab.line:SetPoint("TOPLEFT", 8, -2)
    tab.line:SetPoint("TOPRIGHT", -8, -2)
    tab.line:SetHeight(2)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    tab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tab.icon:SetSize(16, 16)
    tab.icon:SetPoint("LEFT", 12, 2)
    tab.text = tab:CreateFontString(nil, "OVERLAY")
    tab.text:SetFont(font, 11, "OUTLINE")
    tab.text:SetPoint("LEFT", tab.icon, "RIGHT", 5, 0)
    tab.text:SetText("Treasurer")
    local hl = tab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, 0)
    hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetColorTexture(1, 1, 1, 0.08)
    tab:SetScript("OnClick", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
        OpenTreasurer()
    end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Treasurer", 1, 0.82, 0)
        GameTooltip:AddLine("Prices for your bags, auction or vendor, one-click posting and vendor trash bargains.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Blizzard's tabs take the window back
    if not hookedTabs then
        hookedTabs = true
        for _, t in ipairs(list) do
            t:HookScript("OnClick", function() ns.TreasurerTabHide() end)
            -- a disabled tab never clicks, but it still gets the mouse press
            t:HookScript("OnMouseDown", function(self) if not self:IsEnabled() then ns.TreasurerTabHide() end end)
        end
        if f.SetDisplayMode then hooksecurefunc(f, "SetDisplayMode", function() C_Timer.After(0, StyleTabs) end) end
    end
end

local function ShowPanel()
    local f = AHFrame()
    if not (db.treasurer.enabled and f) then return end
    if P:GetParent() ~= f then
        P:SetParent(f)
        P:SetFrameStrata("HIGH")
        f:HookScript("OnHide", function() P:Hide() end)
    end
    SkinAH(f)
    BuildTab(f)
    if tab then tab:SetShown(Docked()) end
    wipe(posted)
    wipe(postedSlot)
    P.mode = "bags"
    if Docked() and not db.treasurer.openTab then
        P:Hide()
        StyleTabs()
        return
    end
    OpenTreasurer()
end

---------------------------------------------------------------------------
-- Mailbox: send auction stuff to your bank alt
---------------------------------------------------------------------------
local function Realm() return GetRealmName and GetRealmName() or "" end
local function Me() return UnitName("player") end

-- your other characters on this realm: ones UglyUI has seen you log into, plus the game's own list
local function MyAlts()
    local seen, out = {}, {}
    local function add(name)
        if name and name ~= "" and name ~= Me() and not seen[name] then seen[name] = true out[#out + 1] = name end
    end
    local alts = db.bags and db.bags.alts
    if type(alts) == "table" then
        for who in pairs(alts) do
            local name, realm = who:match("^([^-]+)-(.*)$")
            if name and realm == Realm() then add(name) end
        end
    end
    local flag = AUTOCOMPLETE_FLAG_ACCOUNT_CHARACTER
    if GetAutoCompleteResults and flag then
        for c = string.byte("A"), string.byte("Z") do
            local ok, a, b = pcall(GetAutoCompleteResults, string.char(c), 20, 1, true, flag, 0)
            if ok and type(a) == "table" then
                for _, r in ipairs(a) do add(type(r) == "table" and r.name or r) end
            elseif ok and type(a) == "string" then
                add(a) if type(b) == "string" then add(b) end
            end
        end
    end
    table.sort(out)
    return out
end

-- profession tools and the like: never mailed
local TOOLS = { [7005] = true, [2901] = true, [5956] = true, [6219] = true, [6256] = true, [6365] = true, [6366] = true,
    [6367] = true, [12225] = true, [19022] = true, [19970] = true, [6218] = true, [6339] = true, [11130] = true,
    [11145] = true, [16207] = true, [4471] = true, [9149] = true, [10498] = true, [5060] = true, [20815] = true }
-- never-send classes in "everything" mode: consumables, bags, class reagents (Ankh...), ammo, quivers, quest items, keys
local KEEP_CLASS = { [0] = true, [1] = true, [5] = true, [6] = true, [11] = true, [12] = true, [13] = true }
local MAIL_MODES = { "auction", "everything" }

-- what goes to the bank alt.
--   auction: what a scan says is worth auctioning (plus trade goods your recipes don't use, if you ticked that)
--   everything: everything tradeable except gray junk, consumables, bags, ammo, class reagents and tools
-- Items you clicked "keep" in the list never go.
local function MailList()
    local out = {}
    local craft = db.craft or {}
    local keep = db.treasurer.noMail
    local mode = db.treasurer.mailMode or "auction"
    local knowRecipes = type(craft.reagents) == "table" and next(craft.reagents) ~= nil
    local pickup = {}
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count, quality, bound, link, locked = SlotInfo(bag, slot)
            if id and not bound and not locked and (quality or 1) >= 1 and not keep[id] and not TOOLS[id] and not ns.IsTool(id)
                and not (craft.keep and craft.keep[id]) and not (db.treasurer.calls and db.treasurer.calls[id] == "keep") then
                local name, _, _, _, _, _, _, _, _, icon, sell, classID = GII(id)
                local go = false
                if name and not KEEP_CLASS[classID or -1] then
                    if mode == "everything" then
                        go = true
                    else
                        local e = { id = id, name = name, sell = sell or 0, count = count, stacks = {} }
                        Judge(e, true)
                        local trade = db.treasurer.sendTrade and knowRecipes and classID == 7 and not craft.reagents[id]
                        go = e.call == "auction" or trade
                    end
                end
                if go then out[#out + 1] = { id = id, bag = bag, slot = slot, link = link or name, name = name, icon = icon, count = count } end
            end
        end
    end
    return out
end

ns.TreasurerMailList = function() return MailList() end

-- For the bank run (Missions): what's still to do with what's in your bags, and where the gold goes
function ns.TreasurerTodo()
    if not (db and db.treasurer.enabled) then return nil end
    local t = { scan = 0, post = 0, postVal = 0, vendor = 0, vendorVal = 0 }
    for _, e in ipairs(SellableItems()) do
        Judge(e)
        if posted[e.id] or e.call == "keep" then   -- nothing left to do with it
        elseif e.call == "unscanned" then t.scan = t.scan + 1
        elseif e.call == "auction" or e.call == "try" then t.post, t.postVal = t.post + 1, t.postVal + (e.ahTotal or 0)
        elseif (e.sell or 0) > 0 then t.vendor, t.vendorVal = t.vendor + 1, t.vendorVal + e.sell * e.count end
    end
    return t
end
function ns.TreasurerHours() return ({ 12, 24, 48 })[db.treasurer.duration or 2] or 24 end
function ns.TreasurerIsBank() return db and db.treasurer.enabled and db.treasurer.bankAlt[Realm()] == Me() or false end
-- who gets the gold and how much: nil when you're not the bank alt, or it's not clear who your main is
function ns.TreasurerHome()
    if not ns.TreasurerIsBank() then return nil end
    local who = db.treasurer.home[Realm()]
    if not who or who == Me() then
        local alts = MyAlts()
        who = #alts == 1 and alts[1] or nil
    end
    return who, math.max(0, math.floor((GetMoney() - (db.treasurer.keepGold or 5) * 10000) / 100) * 100)
end

---------------------------------------------------------------------------
-- The mail window: our theme on it, and the bank-alt pane as a tab inside it
---------------------------------------------------------------------------
local mailSkin, mailTab
local function MailTabs()
    local list = {}
    for i = 1, 4 do local t = _G["MailFrameTab" .. i] if t then list[#list + 1] = t end end
    return list
end

local function SkinMail(f)
    if not db.treasurer.skinAH then return end
    local r, g, b = ns.BorderRGB()
    if not mailSkin then
        mailSkin = {}
        mailSkin.glow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        mailSkin.glow:SetTexture(ns.SOFT)
        mailSkin.glow:SetBlendMode("ADD")
        mailSkin.glow:SetPoint("TOPLEFT", -40, 40)
        mailSkin.glow:SetPoint("BOTTOMRIGHT", 40, -40)
        mailSkin.edge = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        mailSkin.edge:SetAllPoints()
        mailSkin.bg = f:CreateTexture(nil, "BACKGROUND", nil, -6)
        mailSkin.bg:SetPoint("TOPLEFT", 2, -2)
        mailSkin.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        mailSkin.head = f:CreateTexture(nil, "BACKGROUND", nil, -5)
        mailSkin.head:SetPoint("TOPLEFT", 2, -2)
        mailSkin.head:SetPoint("TOPRIGHT", -2, -2)
        mailSkin.head:SetHeight(22)
        mailSkin.line = f:CreateTexture(nil, "BACKGROUND", nil, -4)
        mailSkin.line:SetPoint("TOPLEFT", mailSkin.head, "BOTTOMLEFT")
        mailSkin.line:SetPoint("TOPRIGHT", mailSkin.head, "BOTTOMRIGHT")
        mailSkin.line:SetHeight(1)
        for _, t in pairs(mailSkin) do t.ugly = true end
        for _, k in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "PortraitContainer", "portrait" }) do
            local o = f[k]
            if type(o) == "table" and o.SetAlpha then o:SetAlpha(0) end
        end
        if type(f.TitleContainer) == "table" and f.TitleContainer.GetRegions then
            for _, rg in ipairs({ f.TitleContainer:GetRegions() }) do if rg:GetObjectType() == "Texture" then rg:SetAlpha(0) end end
        end
        for _, rg in ipairs({ f:GetRegions() }) do
            if rg:GetObjectType() == "Texture" and not rg.ugly and rg:GetDrawLayer() ~= "OVERLAY" then rg:SetAlpha(0) end
        end
        -- the inbox / send page art (parchment backgrounds) dimmed, so text stays readable on dark
        for _, n in ipairs({ "InboxFrameBg", "SendMailFrameBg", "OpenMailFrameBg", "MailFrameInset" }) do
            local o = _G[n]
            if type(o) == "table" and o.SetAlpha then o:SetAlpha(0.25) end
        end
    end
    mailSkin.glow:SetVertexColor(r, g, b, 0.15)
    mailSkin.edge:SetColorTexture(r, g, b, 0.9)
    mailSkin.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    mailSkin.head:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    mailSkin.line:SetColorTexture(r, g, b, 0.9)
    for _, c in ipairs({ f:GetChildren() }) do if c ~= _G.UglyUITreasurerMail then Tint(c, r * 0.8, g * 0.8, b * 0.8, 1) end end
end

local MP = CreateFrame("Frame", "UglyUITreasurerMail", UIParent)
MP:SetSize(330, 420)
MP:SetFrameStrata("HIGH")
MP:EnableMouse(true)
MP:Hide()
MP.edge = MP:CreateTexture(nil, "BACKGROUND", nil, -2)
MP.edge:SetAllPoints()
MP.bg = MP:CreateTexture(nil, "BACKGROUND", nil, -1)
MP.bg:SetPoint("TOPLEFT", 2, -2)
MP.bg:SetPoint("BOTTOMRIGHT", -2, 2)
MP.bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
MP.title = MP:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
MP.title:SetPoint("TOPLEFT", 12, -10)
MP.title:SetText("Bank alt")
MP.note = MP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
MP.note:SetPoint("TOPLEFT", 12, -34)
MP.note:SetPoint("RIGHT", -12, 0)
MP.note:SetJustifyH("LEFT")
local altBtns = {}
local sendBtn = SmallBtn(MP, 200, 26, "Send", nil, nil)
MP.sendBtn = sendBtn
local changeBtn = SmallBtn(MP, 70, 20, "change alt", function()
    db.treasurer.bankAlt[Realm()] = nil
    db.treasurer.home[Realm()] = nil
    ns.TreasurerMail()
end, "Pick a different bank alt.")
changeBtn:SetPoint("TOPRIGHT", -10, -10)
local modeBtn = SmallBtn(MP, 200, 22, "", function()
    local cur, idx = db.treasurer.mailMode or "auction", 1
    for i, m in ipairs(MAIL_MODES) do if m == cur then idx = i end end
    db.treasurer.mailMode = MAIL_MODES[idx % #MAIL_MODES + 1]
    ns.TreasurerMail()
end, "What to send. 'Worth auctioning' = what a scan at the AH says sells well. 'Everything tradeable' = all of it except "
    .. "gray junk, consumables, bags, ammo, class reagents (like your Ankh) and profession tools.")
local resetBtn = SmallBtn(MP, 110, 20, "", function()
    wipe(db.treasurer.noMail)
    ns.P("items you kept can be mailed again.")
    ns.TreasurerMail()
end, "Let items you clicked 'keep' go to the bank alt again.")
local mrows = {}
local function MailRow(i)
    local r = mrows[i]
    if r then return r end
    r = CreateFrame("Button", nil, MP)
    r:SetHeight(20)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.name:SetPoint("RIGHT", -60, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.keep = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.keep:SetPoint("RIGHT", -4, 0)
    r.keep:SetText("click: keep")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r:SetScript("OnEnter", function(self)
        self.keep:SetTextColor(1, 0.82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.it then pcall(GameTooltip.SetBagItem, GameTooltip, self.it.bag, self.it.slot) end
        GameTooltip:AddLine("Click to keep this - it won't be mailed again.", 1, 0.82, 0)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self) self.keep:SetTextColor(0.5, 0.5, 0.5) GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        if not self.it then return end
        db.treasurer.noMail[self.it.id] = true
        ns.P(("keeping %s - it won't be mailed."):format(self.it.link or self.it.name))
        ns.TreasurerMail()
    end)
    mrows[i] = r
    return r
end

local function MailDocked() return db.treasurer.dock ~= "side" end

local function StyleMailTabs()
    local r, g, b = ns.BorderRGB()
    local ours = MP:IsShown() and MailDocked()
    local sel = (not ours) and MailFrame and PanelTemplates_GetSelectedTab and PanelTemplates_GetSelectedTab(MailFrame)
    if db.treasurer.skinAH then
        for i, t in ipairs(MailTabs()) do StyleTab(t, sel == i, r, g, b) end
    end
    if ours then   -- same as the auction house: Blizzard's disabled "current" tab must click again
        for _, t in ipairs(MailTabs()) do if t.Enable and not t:IsEnabled() then t:Enable() end end
    end
    if mailTab then
        mailTab.bg:SetColorTexture(0.03, 0.03, 0.05, ours and 0.97 or 0.85)
        mailTab.line:SetColorTexture(r, g, b, 1)
        mailTab.line:SetShown(ours)
        mailTab.text:SetTextColor(ours and 1 or 0.75, ours and 0.85 or 0.75, ours and 0.3 or 0.7)
    end
end

local function HideMailPane()
    if MP:IsShown() and MailDocked() then MP:Hide() StyleMailTabs() end
end

-- fills in the game's own Send page with the gold; you check it and press Send
function ns.TreasurerSendHome()
    local who, amount = ns.TreasurerHome()
    if not who or amount <= 0 or not (MailFrame and MailFrame:IsShown()) then return end
    MP.open = false
    HideMailPane()
    if MailFrameTab2 and MailFrameTab2.Click then pcall(MailFrameTab2.Click, MailFrameTab2) end
    if SendMailNameEditBox then SendMailNameEditBox:SetText(who) end
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("UglyUI: gold from your auctions") end
    if SendMailRadioButton_OnClick then pcall(SendMailRadioButton_OnClick, 1) end
    if MoneyInputFrame_SetCopper and SendMailMoney then pcall(MoneyInputFrame_SetCopper, SendMailMoney, amount) end
    ns.P(("filled in %s for |cffffd200%s|r. Check it, then press Send."):format(Money(amount), who))
end

local function BuildMailTab()
    if mailTab or not MailFrame then return end
    local list = MailTabs()
    local last = list[#list]
    if not last then return end
    mailTab = CreateFrame("Button", "UglyUIMailTab", MailFrame)
    mailTab:SetSize(110, 32)
    mailTab:SetPoint("TOPLEFT", last, "TOPRIGHT", 4, 0)
    mailTab.bg = mailTab:CreateTexture(nil, "BACKGROUND")
    mailTab.bg:SetPoint("TOPLEFT", 4, 0)
    mailTab.bg:SetPoint("BOTTOMRIGHT", -4, 4)
    mailTab.line = mailTab:CreateTexture(nil, "OVERLAY")
    mailTab.line:SetPoint("TOPLEFT", 8, -2)
    mailTab.line:SetPoint("TOPRIGHT", -8, -2)
    mailTab.line:SetHeight(2)
    mailTab.icon = mailTab:CreateTexture(nil, "ARTWORK")
    mailTab.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    mailTab.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mailTab.icon:SetSize(16, 16)
    mailTab.icon:SetPoint("LEFT", 12, 2)
    mailTab.text = mailTab:CreateFontString(nil, "OVERLAY")
    mailTab.text:SetFont(font, 11, "OUTLINE")
    mailTab.text:SetPoint("LEFT", mailTab.icon, "RIGHT", 5, 0)
    mailTab.text:SetText("Bank alt")
    local hl = mailTab:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, 0)
    hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetColorTexture(1, 1, 1, 0.08)
    mailTab:SetScript("OnClick", function()
        MP.open = true
        ns.TreasurerMail()
    end)
    for _, t in ipairs(list) do
        t:HookScript("OnClick", function() MP.open = false HideMailPane() end)
        t:HookScript("OnMouseDown", function(self) if not self:IsEnabled() then MP.open = false HideMailPane() end end)
    end
end

local function SendBatch(alt, list)
    if not (alt and list and #list > 0) then return end
    -- the Send Mail page has to be up for attachments
    if SendMailFrame and not SendMailFrame:IsShown() then
        if MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, MailFrame, 2) end
    end
    for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
        if GetSendMailItem and GetSendMailItem(i) then ns.P("clear the attachments on the Send Mail tab first.") return end
    end
    local pickup = (CT and CT.PickupContainerItem) or PickupContainerItem
    local n = 0
    for i = 1, math.min(#list, ATTACHMENTS_MAX_SEND or 12) do
        local it = list[i]
        ClearCursor()
        pickup(it.bag, it.slot)
        ClickSendMailItemButton(i)
        n = n + 1
    end
    ClearCursor()
    -- fill in Blizzard's own boxes too, so if the game wants you to press Send yourself it's all ready
    local subject = "UglyUI: stuff to sell"
    if SendMailNameEditBox then SendMailNameEditBox:SetText(alt) end
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText(subject) end
    if SendMailFrame_Update then pcall(SendMailFrame_Update) end
    MP.sending = { alt = alt, n = n, t = GetTime() }
    db.treasurer.home[Realm()] = Me()   -- the bank alt sends the gold back to you
    local ok, err = pcall(SendMail, alt, subject, "")
    if not ok then
        ns.LogError("Treasurer", "SendMail: " .. tostring(err))
        MP.sending = nil
        HideMailPane()
        ns.P(("%d item%s attached for %s - press |cffffd200Send|r on the mail window."):format(n, n == 1 and "" or "s", alt))
        return
    end
    ns.P(("mailing %d item%s to %s..."):format(n, n == 1 and "" or "s", alt))
    -- no "sent" from the game in a few seconds: show the filled-in Send page so you can press Send
    C_Timer.After(4, function()
        if MP.sending and GetTime() - MP.sending.t >= 3.9 then
            MP.sending = nil
            HideMailPane()
            ns.P("the mail didn't go by itself - everything's filled in, press |cffffd200Send|r on the mail window.")
        end
    end)
end

function ns.TreasurerMail()
    if not (db and db.treasurer.enabled and MailFrame and MailFrame:IsShown()) then MP:Hide() return end
    db.treasurer.noMail = type(db.treasurer.noMail) == "table" and db.treasurer.noMail or {}
    SkinMail(MailFrame)
    BuildMailTab()
    if mailTab then mailTab:SetShown(MailDocked()) end
    -- ride along with the mail window: it closes whenever the mailbox does (walking away included)
    if MP:GetParent() ~= MailFrame then
        MP:SetParent(MailFrame)
        MP:SetFrameStrata("HIGH")
        MailFrame:HookScript("OnHide", function() MP:Hide() MP.open = false end)
    end
    if mailTab then
        local who = db.treasurer.bankAlt[Realm()]
        local n = who and who ~= Me() and #MailList() or 0
        mailTab.text:SetText(n > 0 and ("Bank alt |cffffd200(%d)|r"):format(n) or "Bank alt")
    end
    MP:ClearAllPoints()
    if MailDocked() then
        if not MP.open then MP:Hide() StyleMailTabs() return end
        MP:SetPoint("TOPLEFT", MailFrame, "TOPLEFT", 4, -24)
        MP:SetPoint("BOTTOMRIGHT", MailFrame, "BOTTOMRIGHT", -4, 4)
        MP:SetFrameLevel(MailFrame:GetFrameLevel() + 300)
    else
        MP:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 6, 0)
        MP:SetSize(300, 420)
    end
    local r, g, b = ns.BorderRGB()
    MP.edge:SetColorTexture(r, g, b, 0.95)
    for _, btn in ipairs({ sendBtn, changeBtn, modeBtn, resetBtn }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
    for _, btn in ipairs(altBtns) do btn:Hide() end
    for _, row in ipairs(mrows) do row:Hide() end
    modeBtn:Hide() resetBtn:Hide()
    local alt = db.treasurer.bankAlt[Realm()]
    if alt == Me() then
        MP.note:SetText(("You're the bank alt (%s). Your other characters can mail you their stuff from here."):format(alt))
        sendBtn:Hide() changeBtn:Show()
        local y = -62
        local function Pick(i, text, f, tip)
            local btn = altBtns[i] or SmallBtn(MP, 200, 22, "", nil, nil)
            altBtns[i] = btn
            btn.t:SetText(text)
            btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", 12, y)
            btn:SetScript("OnClick", f)
            btn:Show()
            y = y - 25
        end
        local who, amount = ns.TreasurerHome()
        if who then
            Pick(1, amount > 0 and ("Send %s to %s"):format(Money(amount), who) or ("No gold to spare for " .. who), function() ns.TreasurerSendHome() end)
            MP.note:SetText(("You're the bank alt (%s). Keeps %dg for deposits; the rest can go home. This fills in the mail, you press Send."):format(alt, db.treasurer.keepGold or 5))
        else
            MP.note:SetText(("You're the bank alt (%s). Who gets the gold? Click one:"):format(alt))
            for i, name in ipairs(MyAlts()) do
                if i <= 10 then Pick(i, name, function() db.treasurer.home[Realm()] = name ns.TreasurerMail() end) end
            end
        end
    elseif not alt then
        local alts = MyAlts()
        MP.note:SetText(#alts > 0 and "Who's your bank alt? Click one:" or
            "No other characters on this realm yet. Log into your bank alt once with UglyUI on and it'll show up here.")
        local y = -58
        for i, name in ipairs(alts) do
            local btn = altBtns[i] or SmallBtn(MP, 200, 22, "", nil, nil)
            altBtns[i] = btn
            btn.t:SetText(name)
            btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", 12, y)
            btn:SetScript("OnClick", function()
                db.treasurer.bankAlt[Realm()] = name
                ns.P(("bank alt set to %s."):format(name))
                ns.TreasurerMail()
            end)
            btn:Show()
            y = y - 25
        end
        sendBtn:Hide() changeBtn:Hide()
    else
        local list = MailList()
        local cost = (GetSendMailPrice and GetSendMailPrice()) or 30
        local mode = db.treasurer.mailMode or "auction"
        MP.note:SetText(("To |cffffffff%s|r - 12 items per mail, one click per mail. Click an item to keep it."):format(alt))
        modeBtn.t:SetText(mode == "everything" and "Sending: everything tradeable" or "Sending: worth auctioning")
        modeBtn:ClearAllPoints()
        modeBtn:SetPoint("TOPLEFT", 12, -56)
        modeBtn:Show()
        local kept = 0
        for _ in pairs(db.treasurer.noMail) do kept = kept + 1 end
        if kept > 0 then
            resetBtn.t:SetText(("unkeep %d item%s"):format(kept, kept == 1 and "" or "s"))
            resetBtn:ClearAllPoints()
            resetBtn:SetPoint("LEFT", modeBtn, "RIGHT", 8, 0)
            resetBtn:Show()
        end
        local batch = math.min(#list, ATTACHMENTS_MAX_SEND or 12)
        local maxRows = math.max(4, math.floor(((MP:GetHeight() or 420) - 140) / 21))
        for i = 1, math.min(batch, maxRows) do
            local it = list[i]
            local row = MailRow(i)
            row.it = it
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 12, -86 - (i - 1) * 21)
            row:SetPoint("RIGHT", -12, 0)
            row.icon:SetTexture(it.icon)
            row.name:SetText((it.count > 1 and (it.count .. "x ") or "") .. (it.link or it.name))
            row:Show()
        end
        sendBtn:ClearAllPoints()
        sendBtn:SetPoint("BOTTOMLEFT", 12, 12)
        sendBtn:SetWidth(math.max(200, (MP:GetWidth() or 300) - 24))
        if #list > 0 then
            sendBtn.t:SetText(("Send %d item%s to %s%s  (postage ~%s)"):format(batch, batch == 1 and "" or "s", alt,
                #list > batch and (" - %d more after"):format(#list - batch) or "", Money(cost * batch)))
            sendBtn:SetScript("OnClick", function() SendBatch(alt, list) end)
            sendBtn:Enable() sendBtn:SetAlpha(1)
        else
            sendBtn.t:SetText(mode == "everything" and "Nothing tradeable to send" or "Nothing worth auctioning (scan at the AH, or send everything)")
            sendBtn:SetScript("OnClick", nil)
            sendBtn:Disable() sendBtn:SetAlpha(0.5)
        end
        sendBtn:Show() changeBtn:Show()
    end
    MP:Show()
    StyleMailTabs()
end

---------------------------------------------------------------------------
-- "Auction successful" / "Auction expired" mails: learn how our posts did
---------------------------------------------------------------------------
local function SubjectPattern(fmt, fallback)
    fmt = fmt or fallback
    local pat = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
    return "^" .. pat .. "$"
end

local function CheckInbox()
    if not (GetInboxNumItems and GetInboxHeaderInfo) then return end
    local soldPat = SubjectPattern(AUCTION_SOLD_MAIL_SUBJECT, "Auction successful: %s")
    local expPat = SubjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT, "Auction expired: %s")
    local seen, now = db.treasurer.mailSeen, Now()
    for i = 1, (GetInboxNumItems() or 0) do
        local _, _, _, subject, money, _, daysLeft = GetInboxHeaderInfo(i)
        if subject then
            local soldName = subject:match(soldPat)
            local expName = subject:match(expPat)
            local name = soldName or expName
            local pend = name and db.treasurer.pending[name]
            if pend and #pend > 0 then
                -- a mail's expiry time is fixed, so this key stays the same every time we see it
                local key = subject .. "|" .. (money or 0) .. "|" .. math.floor((now + (daysLeft or 0) * 86400) / 21600)
                if not seen[key] then
                    seen[key] = now
                    local p = table.remove(pend, 1)
                    local tr = db.treasurer.tries[p.id] or {}
                    if soldName then
                        tr.sold, tr.n = p.unit, 0
                        ns.P(("your %s sold - remembering %s each."):format(name, Money(p.unit)))
                    else
                        tr.n = (tr.n or 0) + 1
                        if tr.sold and tr.sold >= p.unit then tr.sold = nil end   -- that price doesn't work anymore
                        ns.P(("your %s didn't sell (%d time%s) - %s"):format(name, tr.n, tr.n == 1 and "" or "s",
                            tr.n >= #TRY_STEPS and "vendor it next time." or "it'll try cheaper next time."))
                    end
                    db.treasurer.tries[p.id] = tr
                end
            end
        end
    end
    -- forget old bookkeeping
    for k, t in pairs(seen) do if now - t > 40 * 86400 then seen[k] = nil end end
    for name, pend in pairs(db.treasurer.pending) do
        for j = #pend, 1, -1 do if now - (pend[j].t or 0) > 10 * 86400 then table.remove(pend, j) end end
        if #pend == 0 then db.treasurer.pending[name] = nil end
    end
end

---------------------------------------------------------------------------
-- Mailbox gold: a bar over the mail window with how much gold is waiting in your mail
---------------------------------------------------------------------------
local MG = CreateFrame("Frame", "UglyUIMailGold", UIParent)
MG:SetHeight(40)
MG:Hide()
MG.edge = MG:CreateTexture(nil, "BACKGROUND", nil, -2)
MG.edge:SetAllPoints()
MG.bg = MG:CreateTexture(nil, "BACKGROUND", nil, -1)
MG.bg:SetPoint("TOPLEFT", 1, -1) MG.bg:SetPoint("BOTTOMRIGHT", -1, 1)
MG.coin = MG:CreateTexture(nil, "ARTWORK")
MG.coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
MG.coin:SetSize(28, 28)
MG.coin:SetPoint("LEFT", 6, 0)
MG.coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
MG.text = MG:CreateFontString(nil, "OVERLAY", "GameFontNormal")
MG.text:SetPoint("TOPLEFT", MG.coin, "TOPRIGHT", 8, 0)
MG.text:SetJustifyH("LEFT")
MG.sub = MG:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
MG.sub:SetPoint("BOTTOMLEFT", MG.coin, "BOTTOMRIGHT", 8, 0)
MG.sub:SetJustifyH("LEFT")
MG.take = CreateFrame("Button", nil, MG, "UIPanelButtonTemplate")
MG.take:SetSize(104, 22)
MG.take:SetPoint("RIGHT", -8, 0)
MG.take:SetText("Take all gold")
MG.sub:SetPoint("RIGHT", MG.take, "LEFT", -6, 0)
MG.session = {}

local function MailGoldCount()
    local t = { gold = 0, n = 0, ah = 0, ahN = 0, other = 0, otherN = 0, cod = 0 }
    if not (GetInboxNumItems and GetInboxHeaderInfo) then return t end
    local soldPat = SubjectPattern(AUCTION_SOLD_MAIL_SUBJECT, "Auction successful: %s")
    local shown, total = GetInboxNumItems()
    shown = shown or 0
    for i = 1, shown do
        local _, _, _, subject, money, cod = GetInboxHeaderInfo(i)
        if money and money > 0 then
            t.gold, t.n = t.gold + money, t.n + 1
            if subject and subject:match(soldPat) then t.ah, t.ahN = t.ah + money, t.ahN + 1
            else t.other, t.otherN = t.other + money, t.otherN + 1 end
        end
        if cod and cod > 0 then t.cod = t.cod + cod end
    end
    t.shown, t.total = shown, math.max(total or 0, shown)
    return t
end
ns.TreasurerMailGold = MailGoldCount

local function MailGold()
    local T = db and db.treasurer
    if not (T and T.enabled and T.mailGold and MailFrame and MailFrame:IsShown()) then MG:Hide() return end
    if MG:GetParent() ~= MailFrame then
        MG:SetParent(MailFrame)
        MG:ClearAllPoints()
        MG:SetPoint("BOTTOMLEFT", MailFrame, "TOPLEFT", 0, 4)
        MG:SetPoint("BOTTOMRIGHT", MailFrame, "TOPRIGHT", 0, 4)
        MG:SetFrameLevel(MailFrame:GetFrameLevel() + 5)
    end
    local r, g, b = ns.BorderRGB()
    MG.edge:SetColorTexture(r, g, b, 0.9)
    MG.bg:SetColorTexture(0.025, 0.025, 0.04, 0.96)
    local t = MailGoldCount()
    MG.text:SetText("Gold in your mail:  |cffffffff" .. Money(t.gold) .. "|r")
    local parts = {}
    if t.ahN > 0 then parts[#parts + 1] = ("%d sold: %s"):format(t.ahN, Money(t.ah)) end
    if t.otherN > 0 then parts[#parts + 1] = ("other: %s"):format(Money(t.other)) end
    local got = MG.session.start and GetMoney() - MG.session.start or 0
    if got > 0 then parts[#parts + 1] = "|cff44ff66taken: " .. Money(got) .. "|r" end
    if t.cod > 0 then parts[#parts + 1] = "|cffff8040C.O.D. " .. Money(t.cod) .. "|r" end
    if t.total > t.shown then parts[#parts + 1] = ("|cffaaaaaa+%d mails not loaded yet|r"):format(t.total - t.shown) end
    if #parts == 0 then parts[1] = t.shown == 0 and "Your mailbox is empty." or "No gold in your mail." end
    MG.sub:SetText(table.concat(parts, "   "))
    MG.take:SetShown(T.mailTake and t.gold > 0 and not MG.taking)
    MG:Show()
    -- one line in chat the first time the mailbox has loaded
    if T.mailGoldChat and not MG.session.told and t.shown > 0 then
        MG.session.told = true
        if t.gold > 0 then
            ns.P(("mailbox: %s waiting%s."):format(Money(t.gold),
                t.ahN > 0 and (" - %d auction%s sold for %s"):format(t.ahN, t.ahN == 1 and "" or "s", Money(t.ah)) or ""))
        end
    end
end
ns.TreasurerMailGoldRefresh = MailGold

-- takes the gold out of every mail, one at a time (the server needs a moment between them)
local function TakeNext(tries)
    if not (MailFrame and MailFrame:IsShown()) or tries > 200 then MG.taking = nil MailGold() return end
    for i = (GetInboxNumItems() or 0), 1, -1 do
        local _, _, _, _, money, cod = GetInboxHeaderInfo(i)
        if money and money > 0 and not (cod and cod > 0) then
            TakeInboxMoney(i)
            C_Timer.After(0.6, function() ns.Guard("Treasurer", TakeNext, tries + 1) end)
            return
        end
    end
    MG.taking = nil
    MailGold()
    local got = MG.session.start and GetMoney() - MG.session.start or 0
    if got > 0 then ns.P("took " .. Money(got) .. " out of your mail.") end
end
MG.take:SetScript("OnClick", function()
    if MG.taking then return end
    MG.taking = true
    MG.take:Hide()
    TakeNext(0)
end)
MG.take:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Take all gold")
    GameTooltip:AddLine("Takes the gold out of every mail (not C.O.D. ones). Items stay in the mail.", 1, 1, 1, true)
    GameTooltip:Show()
end)
MG.take:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Gray junk at vendors
---------------------------------------------------------------------------
local function SellJunk()
    if not (db.treasurer.enabled and db.treasurer.sellJunk) then return end
    local list, total = {}, 0
    for bag = 0, ns.LastBag() do
        for slot = 1, NumSlots(bag) do
            local id, count, quality, _, _, locked = SlotInfo(bag, slot)
            local flip = db.treasurer.flips[id]
            local flipOK = type(flip) == "number" and (Now() - flip) < 3 * 86400
                and not (db.craft and db.craft.reagents and db.craft.reagents[id])
            if id and not locked and (quality == 0 or flipOK) and not ns.IsTool(id) then
                if flipOK then db.treasurer.flips[id] = nil end   -- one round of selling per bargain
                local price = SellPrice(id)
                if price > 0 then list[#list + 1] = { bag, slot } total = total + price * count end
            end
        end
    end
    if #list == 0 then return end
    local sellFn = (CT and CT.UseContainerItem) or UseContainerItem
    for i, it in ipairs(list) do
        C_Timer.After((i - 1) * 0.12, function()
            if MerchantFrame and MerchantFrame:IsShown() then pcall(sellFn, it[1], it[2]) end
        end)
    end
    ns.P(("sold %d junk and bargain item%s for %s."):format(#list, #list == 1 and "" or "s", Money(total)))
end

---------------------------------------------------------------------------
-- Vendor list: items the last auction scan marked VENDOR, each with a checkbox, and "Sell all marked"
---------------------------------------------------------------------------
local VP = CreateFrame("Frame", "UglyUITreasurerVendor", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
VP:SetSize(250, 330)
VP:SetFrameStrata("HIGH")
VP:EnableMouse(true)
VP:Hide()
if VP.SetBackdrop then
    VP:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    VP:SetBackdropColor(0.03, 0.03, 0.05, 0.95)
end
VP.title = VP:CreateFontString(nil, "OVERLAY", "GameFontNormal")
VP.title:SetPoint("TOPLEFT", 10, -8)
VP.title:SetText("Marked to vendor")
VP.close = CreateFrame("Button", nil, VP, "UIPanelCloseButton")
VP.close:SetPoint("TOPRIGHT", 2, 2)
VP.close:SetScript("OnClick", function() VP:Hide() VP.closed = true end)
VP.allBox = CreateFrame("CheckButton", nil, VP, "UICheckButtonTemplate")
VP.allBox:SetSize(20, 20)
VP.allBox:SetPoint("TOPLEFT", 6, -26)
VP.allLabel = VP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
VP.allLabel:SetPoint("LEFT", VP.allBox, "RIGHT", 2, 0)
VP.allLabel:SetText("All")
VP.scroll = CreateFrame("ScrollFrame", nil, VP, "UIPanelScrollFrameTemplate")
VP.scroll:SetPoint("TOPLEFT", 6, -48)
VP.scroll:SetPoint("BOTTOMRIGHT", -28, 58)
VP.child = CreateFrame("Frame", nil, VP.scroll)
VP.child:SetSize(210, 10)
VP.scroll:SetScrollChild(VP.child)
VP.total = VP:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
VP.total:SetPoint("BOTTOMLEFT", 10, 38)
VP.sell = CreateFrame("Button", nil, VP, "UIPanelButtonTemplate")
VP.sell:SetSize(230, 24)
VP.sell:SetPoint("BOTTOM", 0, 8)
VP.sell:SetText("Sell all marked")
VP.rows, VP.items = {}, {}

local function VendorItems()
    local out = {}
    for _, e in ipairs(SellableItems()) do
        if e.sell > 0 and db.treasurer.marks and db.treasurer.marks[e.id] == "V" and not ns.TreasurerOld(e.id) then out[#out + 1] = e end
    end
    -- soulbound gear that's a downgrade (the bags put a V on it; it can't go on the auction house)
    if ns.BagsBoundDowngrade then
        local byID = {}
        for bag = 0, ns.LastBag() do
            for slot = 1, NumSlots(bag) do
                local id, count, _, bound, link, locked = SlotInfo(bag, slot)
                if id and bound ~= false and not ns.IsTool(id) then   -- the old bag API can't say: the check below looks itself
                    local ok, yes = pcall(ns.BagsBoundDowngrade, bag, slot, id, link)
                    local name, _, _, _, _, _, _, _, _, _, sell = GII(link or id)
                    if ok and yes and name and (sell or 0) > 0 then
                        local e = byID[id]
                        if not e then
                            e = { id = id, name = name, link = link, count = 0, sell = sell, stacks = {}, bound = true }
                            byID[id] = e
                            out[#out + 1] = e
                        end
                        e.count = e.count + (count or 1)
                        e.stacks[#e.stacks + 1] = { bag = bag, slot = slot, count = count or 1, locked = locked }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.sell * a.count > b.sell * b.count end)
    return out
end

local VendorRefresh
local function VRow(i)
    local r = VP.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, VP.child)
    r:SetSize(210, 22)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    r.box = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.box:SetSize(20, 20)
    r.box:SetPoint("LEFT", 0, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", r.box, "RIGHT", 2, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", -64, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.val:SetPoint("RIGHT", -2, 0)
    local function Toggle(self)
        local e = (self.e or self:GetParent().e)
        if not e then return end
        local keep = db.treasurer.vendorKeep
        if keep[e.id] then keep[e.id] = nil else keep[e.id] = true end
        VendorRefresh()
    end
    r.box:SetScript("OnClick", Toggle)
    r:SetScript("OnClick", Toggle)
    r:SetScript("OnEnter", function(self)
        if not self.e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.e.link then GameTooltip:SetHyperlink(self.e.link) else GameTooltip:AddLine(self.e.name) end
        if self.e.bound then GameTooltip:AddLine("Soulbound and either a downgrade or something your class can't use, so it can't go on the auction house.", 1, 0.82, 0.2, true) end
        GameTooltip:AddLine("Unchecked items stay in your bags (and stay unchecked next time).", 0.7, 0.7, 0.75, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    VP.rows[i] = r
    return r
end

VendorRefresh = function()
    local atVendor = MerchantFrame and MerchantFrame:IsShown()
    local atAH = (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
    if not atVendor and not atAH then VP:Hide() return end
    local list = (atVendor and db.treasurer.vendorList ~= false) and VendorItems() or {}
    VP.items = list
    local canSell = #list > 0
    local canRecent = VP.RecentCount(atVendor, atAH) > 0
    if not canSell and not canRecent then VP:Hide() return end
    local mode = VP.userMode or "sell"
    if mode == "sell" and not canSell then mode = "recent" end
    if mode == "recent" and not canRecent then mode = "sell" end
    VP.mode = mode
    local br, bg, bb = ns.BorderRGB()
    for _, t in ipairs({ { VP.tabSell, "sell", canSell }, { VP.tabRecent, "recent", canRecent } }) do
        local b, m, ok = t[1], t[2], t[3]
        b:SetShown(ok)
        b.line:SetColorTexture(br, bg, bb, 1)
        b.line:SetShown(mode == m)
        b.t:SetTextColor(mode == m and 1 or 0.6, mode == m and 0.82 or 0.6, mode == m and 0 or 0.6)
    end
    if canRecent and not canSell then VP.tabRecent:SetPoint("TOPLEFT", 10, -5) else VP.tabRecent:SetPoint("TOPLEFT", 134, -5) end
    local sellMode = mode == "sell"
    VP.allBox:SetShown(sellMode)
    VP.allLabel:SetShown(sellMode)
    VP.sell:SetShown(sellMode)
    VP.child:SetShown(sellMode)
    VP.rchild:SetShown(not sellMode)
    VP.scroll:SetScrollChild(sellMode and VP.child or VP.rchild)
    if not sellMode then
        VP.RecentRefresh(atVendor, atAH)
        if VP.SetBackdropBorderColor then VP:SetBackdropBorderColor(br, bg, bb, 0.9) end
        VP:Show()
        VP.Place()
        return
    end
    local keep, sum, n = db.treasurer.vendorKeep, 0, 0
    for i, e in ipairs(list) do
        local r = VRow(i)
        r.e = e
        r.icon:SetTexture(GetItemIcon and GetItemIcon(e.id) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)))
        r.name:SetText((e.link or e.name) .. (e.count > 1 and (" x" .. e.count) or ""))
        r.val:SetText(Money(e.sell * e.count))
        local on = not keep[e.id]
        r.box:SetChecked(on)
        r:SetAlpha(on and 1 or 0.5)
        if on then sum, n = sum + e.sell * e.count, n + 1 end
        r:Show()
    end
    for i = #list + 1, #VP.rows do VP.rows[i]:Hide() end
    VP.child:SetHeight(math.max(10, #list * 22))
    VP.allBox:SetChecked(n == #list)
    VP.total:SetText(("%d of %d checked: %s"):format(n, #list, Money(sum)))
    VP.sell:SetEnabled(n > 0 and not VP.selling)
    local r, g, b = ns.BorderRGB()
    if VP.SetBackdropBorderColor then VP:SetBackdropBorderColor(r, g, b, 0.9) end
    VP:Show()
    VP.Place()
end

-- sit beside the crafting helper's "Crafting leftovers" panel when it's up, instead of on top of it
function VP.Place()
    if not VP:IsShown() then return end
    local LP = _G.UglyUICraftLeftovers
    VP:ClearAllPoints()
    if not (MerchantFrame and MerchantFrame:IsShown()) then
        -- at the auction house: beside the window (or beside the Treasurer side panel)
        local ah = (AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame) or AuctionFrame
        local anchor = (P:IsShown() and db.treasurer.dock == "side") and P or ah
        if anchor then VP:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0) end
        return
    end
    if LP and LP:IsShown() then
        VP:SetPoint("TOPLEFT", LP, "BOTTOMLEFT", 0, -4)   -- under the leftovers panel
    else
        VP:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
    end
    if not VP.lpHooked and LP then   -- it can open or close after us
        VP.lpHooked = true
        LP:HookScript("OnShow", function() VP.Place() end)
        LP:HookScript("OnHide", function() VP.Place() end)
        LP:HookScript("OnSizeChanged", function() VP.Place() end)
    end
end

VP.allBox:SetScript("OnClick", function(self)
    local keep = db.treasurer.vendorKeep
    for _, e in ipairs(VP.items) do keep[e.id] = (not self:GetChecked()) or nil end
    VendorRefresh()
end)

VP.sell:SetScript("OnClick", function()
    local keep, todo, total = db.treasurer.vendorKeep, {}, 0
    for _, e in ipairs(VP.items) do
        if not keep[e.id] then
            for _, s in ipairs(e.stacks) do
                if not s.locked then todo[#todo + 1] = { s.bag, s.slot, e.id } total = total + e.sell * s.count end
            end
        end
    end
    if #todo == 0 then return end
    VP.selling = true
    VP.sell:SetEnabled(false)
    local sellFn = (CT and CT.UseContainerItem) or UseContainerItem
    for i, it in ipairs(todo) do
        C_Timer.After((i - 1) * 0.15, function()
            -- only if that slot still holds the same item (bags can shift while selling)
            if MerchantFrame and MerchantFrame:IsShown() and SlotInfo(it[1], it[2]) == it[3] then pcall(sellFn, it[1], it[2]) end
            if i == #todo then
                VP.selling = false
                C_Timer.After(0.5, function() ns.Guard("Treasurer", VendorRefresh) end)
            end
        end)
    end
    ns.P(("selling %d stack%s marked vendor for about %s.%s"):format(#todo, #todo == 1 and "" or "s", Money(total),
        #todo > 12 and " (the vendor's buyback tab only keeps the last 12)" or ""))
end)
VP.sell:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Sell all marked")
    GameTooltip:AddLine("Sells every checked item. The vendor's Buyback tab keeps only your last 12 sales.", 1, 1, 1, true)
    GameTooltip:Show()
end)
VP.sell:SetScript("OnLeave", function() GameTooltip:Hide() end)


---------------------------------------------------------------------------
-- Recent buys: a second tab on that panel with your last 20 purchases (vendor and auction house).
-- At a vendor that sells it, click buys the same amount again. Auction house buys: click finds it in the Buy tab.
---------------------------------------------------------------------------
local RECENT_MAX = 20
local rebuyArg   -- while we're buying again in chunks, the full amount to remember

local function CharKey() return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "") end
local function RecentList()
    local T = db.treasurer
    if type(T.recent) ~= "table" then T.recent = {} end
    local k = CharKey()
    if type(T.recent[k]) ~= "table" then T.recent[k] = {} end
    return T.recent[k]
end
local function AHShown()
    return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown()) or false
end
local function AtVendor() return MerchantFrame and MerchantFrame:IsShown() or false end

local function AddRecent(e)
    if not (db and db.treasurer.enabled) or not e.id then return end
    local list = RecentList()
    for i = #list, 1, -1 do
        if list[i].id == e.id and list[i].src == e.src then table.remove(list, i) end
    end
    e.t = time()
    table.insert(list, 1, e)
    for i = #list, RECENT_MAX + 1, -1 do list[i] = nil end
    if VP:IsShown() and VP.mode == "recent" then
        C_Timer.After(0.3, function() ns.Guard("Treasurer", VendorRefresh) end)
    end
end

local function MerchInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then return info.name, info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
    end
    if GetMerchantItemInfo then
        local name, _, price, stack, avail, _, _, ext = GetMerchantItemInfo(i)
        return name, price, stack, avail, ext
    end
end
local function MerchID(i)
    if GetMerchantItemID then
        local id = GetMerchantItemID(i)
        if id then return id end
    end
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    return link and tonumber(link:match("item:(%d+)"))
end
local function FindMerch(id)
    local n = GetMerchantNumItems and GetMerchantNumItems() or 0
    for i = 1, n do if MerchID(i) == id then return i end end
end

-- remember purchases
if BuyMerchantItem then
    hooksecurefunc("BuyMerchantItem", function(i, qty)
        ns.Guard("Treasurer", function()
            local id = MerchID(i)
            if not id then return end
            local name, price, stack, _, ext = MerchInfo(i)
            local arg = rebuyArg or qty
            local unit = (price and price > 0 and stack and stack > 0) and price / stack or nil
            AddRecent({ id = id, name = name, link = GetMerchantItemLink and GetMerchantItemLink(i), src = "vendor",
                arg = arg, qty = arg or stack or 1, unit = unit, ext = ext and true or nil,
                vendor = UnitName("npc"), zone = GetRealZoneText and GetRealZoneText() })
        end)
    end)
end
local function AHBuy(id, qty, name, link)
    if not id then return end
    if not name then name, link = GII(id) end
    AddRecent({ id = id, name = name, link = link, src = "ah", qty = qty or 1 })
end
if C_AuctionHouse then
    if C_AuctionHouse.ConfirmCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, qty) ns.Guard("Treasurer", AHBuy, id, qty) end)
    end
    if C_AuctionHouse.PlaceBid then
        hooksecurefunc(C_AuctionHouse, "PlaceBid", function()
            ns.Guard("Treasurer", function()
                local key
                pcall(function()
                    local bf = AuctionHouseFrame.ItemBuyFrame
                    key = bf.itemKey or (bf.GetItemKey and bf:GetItemKey())
                end)
                if key and key.itemID then AHBuy(key.itemID, 1) end
            end)
        end)
    end
end
if PlaceAuctionBid and GetAuctionItemInfo then
    hooksecurefunc("PlaceAuctionBid", function(list, index, bid)
        ns.Guard("Treasurer", function()
            local name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = GetAuctionItemInfo(list, index)
            local link = GetAuctionItemLink and GetAuctionItemLink(list, index)
            itemId = itemId or (link and tonumber(link:match("item:(%d+)")))
            if itemId and buyout and buyout > 0 and bid and bid >= buyout then AHBuy(itemId, count, name, link) end   -- buyouts, not bids
        end)
    end)
end

local function Rebuy(e, one)
    local i = FindMerch(e.id)
    local label = e.link or e.name or "That item"
    if not i then
        ns.P(label .. " isn't sold here" .. (e.vendor and (" - you bought it from " .. e.vendor .. (e.zone and (" in " .. e.zone) or "")) or "") .. ".")
        return
    end
    local _, price, stack, avail, ext = MerchInfo(i)
    if ext then ns.P(label .. " costs more than gold (tokens or honor) - buy it in the vendor window so you see the price.") return end
    if avail and avail == 0 then ns.P(label .. " is sold out here right now.") return end
    local arg = (not one) and e.arg or nil       -- nil = one of the vendor's batches
    stack = (stack and stack > 0) and stack or 1
    local want = arg or stack
    if price and price > 0 and GetMoney() < price * want / stack then
        ns.P(("not enough gold - %s x%d costs %s."):format(label, want, Money(math.ceil(price * want / stack))))
        return
    end
    local max = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)
    if not arg or not max or max <= 0 or arg <= max then
        BuyMerchantItem(i, arg)
        return
    end
    -- more than one stack's worth: buy it in pieces
    local left, n = arg, 0
    rebuyArg = arg
    while left > 0 do
        local take = math.min(max, left)
        left = left - take
        C_Timer.After(n * 0.25, function()
            if AtVendor() then rebuyArg = arg; BuyMerchantItem(i, take) end
            if left <= 0 then rebuyArg = nil end
        end)
        n = n + 1
    end
    C_Timer.After(n * 0.25 + 0.1, function() rebuyArg = nil end)
end

-- the two tabs at the top of the panel
VP.mode = "sell"
VP.title:Hide()
local function VTab(text, mode, x)
    local b = CreateFrame("Button", nil, VP)
    b:SetPoint("TOPLEFT", x, -5)
    b:SetHeight(20)
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.t:SetPoint("LEFT", 0, 1)
    b.t:SetText(text)
    b:SetWidth(math.max(40, (b.t:GetStringWidth() or 80) + 4))
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", 0, 0)
    b:SetScript("OnClick", function() VP.userMode = mode; VendorRefresh() end)
    return b
end
VP.tabSell = VTab("Marked to vendor", "sell", 10)
VP.tabRecent = VTab("Recent buys", "recent", 134)

VP.rchild = CreateFrame("Frame", nil, VP.scroll)
VP.rchild:SetSize(210, 10)
VP.rchild:Hide()
VP.rrows = {}

local function RRow(i)
    local r = VP.rrows[i]
    if r then return r end
    r = CreateFrame("Button", nil, VP.rchild)
    r:SetSize(210, 22)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 2, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", -58, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.val:SetPoint("RIGHT", -2, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r:SetScript("OnClick", function(self, button)
        local e = self.e
        if not e then return end
        if button == "RightButton" then
            local list = RecentList()
            for k = #list, 1, -1 do if list[k] == e then table.remove(list, k) end end
            VendorRefresh()
        elseif AHShown() and not AtVendor() then
            SearchBuyTab(e.name or (GII(e.id)), e.id)
        elseif e.src == "ah" then
            ns.P((e.link or e.name or "that") .. " came from the auction house - click it there to find it.")
        elseif AtVendor() then
            Rebuy(e, IsShiftKeyDown())
        end
    end)
    r:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link then GameTooltip:SetHyperlink(e.link) elseif e.id then GameTooltip:SetItemByID(e.id) end
        local from = e.src == "ah" and "the auction house" or (e.vendor or "a vendor")
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(("Last bought: %d from %s%s"):format(e.qty or 1, from, (e.src ~= "ah" and e.zone) and (" (" .. e.zone .. ")") or ""), 0.6, 0.9, 1, true)
        GameTooltip:AddLine(("In your bags: %d"):format(GetItemCount and GetItemCount(e.id) or 0), 0.8, 0.8, 0.8)
        if AHShown() and not AtVendor() then
            GameTooltip:AddLine("Click: find it in the Buy tab.", 0.7, 0.7, 0.7, true)
        elseif e.src == "ah" then
            GameTooltip:AddLine("Click at the auction house: find it in the Buy tab.", 0.7, 0.7, 0.7, true)
        elseif self.here then
            GameTooltip:AddLine(("Click: buy %d again.  Shift-click: buy one batch."):format(e.qty or 1), 0.7, 0.7, 0.7, true)
        else
            GameTooltip:AddLine("This vendor doesn't sell it.", 1, 0.5, 0.4, true)
        end
        GameTooltip:AddLine("Right-click: take it off the list.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    VP.rrows[i] = r
    return r
end

local function RecentRefresh(atVendor, atAH)
    local list = RecentList()
    local n = 0
    for _, e in ipairs(list) do
        local show = atVendor or atAH
        if show then
            n = n + 1
            local r = RRow(n)
            r.e = e
            if not e.name or not e.link then
                local nm, lk = GII(e.id)
                e.name, e.link = e.name or nm, e.link or lk
            end
            r.icon:SetTexture(GetItemIcon and GetItemIcon(e.id) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)))
            r.name:SetText((e.link or e.name or ("item " .. e.id)) .. ((e.qty or 1) > 1 and (" x" .. e.qty) or ""))
            r.here = (e.src == "vendor" and atVendor and FindMerch(e.id)) and true or false
            if e.src == "ah" then
                r.val:SetText("|cff88bbffAH|r")
                r:SetAlpha(atAH and 1 or 0.5)
            elseif atAH and not atVendor then
                local cost = e.unit and e.unit * (e.qty or 1)
                r.val:SetText(e.ext and "|cffaaaaaatokens|r" or (cost and cost > 0 and Money(math.ceil(cost)) or ""))
                r:SetAlpha(1)
            else
                local cost = e.unit and e.unit * (e.qty or 1)
                r.val:SetText(e.ext and "|cffaaaaaatokens|r" or (cost and cost > 0 and Money(math.ceil(cost)) or ""))
                r:SetAlpha(r.here and 1 or 0.45)
            end
            r:Show()
        end
    end
    for i = n + 1, #VP.rrows do VP.rrows[i]:Hide() end
    VP.rchild:SetHeight(math.max(10, n * 22))
    VP.total:SetText(n == 0 and "Nothing bought yet - your next buys show up here." or (atVendor and "Click to buy again - right-click removes" or "Click to find it in the Buy tab"))
    return n
end
VP.RecentRefresh = RecentRefresh
VP.RecentCount = function(atVendor, atAH)
    if db.treasurer.recentList == false then return 0 end
    if atAH and not atVendor and db.treasurer.recentAH == false then return 0 end
    if atAH and not atVendor then return 1 end   -- always there at the auction house (says so when it's empty)
    return #RecentList()
end

local function VendorShow()
    VP.closed = false
    if db.treasurer.vendorList == false and db.treasurer.recentList == false then VP:Hide() return end
    VendorRefresh()
end
ns.TreasurerRecentShow = function()
    if AtVendor() then return end
    VP.closed = false
    VendorRefresh()
end


---------------------------------------------------------------------------
-- Shopping list: type items in, Alt-click items anywhere, or send the crafting helper's list. At the
-- auction house a click opens the item's buy page; at a vendor that sells it, a click buys what's left.
-- Ticks itself off as the things land in your bags.
---------------------------------------------------------------------------
local SCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local function Count(id) local ok, n = pcall(SCount, id) return ok and tonumber(n) or 0 end
local function ShopList()
    local T = db.treasurer
    if type(T.shopping) ~= "table" then T.shopping = {} end
    local k = CharKey()
    if type(T.shopping[k]) ~= "table" then T.shopping[k] = {} end
    return T.shopping[k]
end
local function Got(e)
    if not e.id then return 0 end
    local n = Count(e.id)
    if n < (e.base or 0) then e.base = n end   -- you used some: don't count backwards
    return n - (e.base or 0)
end
local function Done(e) return e.id and Got(e) >= e.qty end

local SL = CreateFrame("Frame", "UglyUIShoppingList", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
SL:SetSize(270, 300)
SL:SetFrameStrata("HIGH")
SL:SetClampedToScreen(true)
SL:SetMovable(true)
SL:EnableMouse(true)
SL:Hide()
tinsert(UISpecialFrames, "UglyUIShoppingList")
if SL.SetBackdrop then
    SL:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    SL:SetBackdropColor(0.03, 0.03, 0.05, 0.95)
end
SL:RegisterForDrag("LeftButton")
SL:SetScript("OnDragStart", function(self) self:StartMoving() end)
SL:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self.moved = true
    local p, _, rp, x, y = self:GetPoint()
    db.treasurer.shopPoint = { p, rp, x, y }
end)
SL.title = SL:CreateFontString(nil, "OVERLAY", "GameFontNormal")
SL.title:SetPoint("TOPLEFT", 10, -8)
SL.title:SetText("Shopping list")
SL.close = CreateFrame("Button", nil, SL, "UIPanelCloseButton")
SL.close:SetPoint("TOPRIGHT", 2, 2)
SL.close:SetScript("OnClick", function() SL:Hide() SL.closedHere = true end)
SL.box = CreateFrame("EditBox", nil, SL, "InputBoxTemplate")
SL.box:SetSize(240, 18)
SL.box:SetPoint("TOPLEFT", 14, -28)
SL.box:SetAutoFocus(false)
SL.box.hint = SL.box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
SL.box.hint:SetPoint("LEFT", 2, 0)
SL.box.hint:SetText("Add: 20 Heavy Leather, then Enter")
SL.scroll = CreateFrame("ScrollFrame", nil, SL, "UIPanelScrollFrameTemplate")
SL.scroll:SetPoint("TOPLEFT", 6, -52)
SL.scroll:SetPoint("BOTTOMRIGHT", -28, 52)
SL.child = CreateFrame("Frame", nil, SL.scroll)
SL.child:SetSize(230, 10)
SL.scroll:SetScrollChild(SL.child)
SL.total = SL:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
SL.total:SetPoint("BOTTOMLEFT", 10, 36)
SL.total:SetPoint("RIGHT", -10, 0)
SL.total:SetJustifyH("LEFT")
SL.clear = CreateFrame("Button", nil, SL, "UIPanelButtonTemplate")
SL.clear:SetSize(120, 22)
SL.clear:SetPoint("BOTTOMLEFT", 8, 8)
SL.clear:SetText("Clear bought")
SL.buy = CreateFrame("Button", nil, SL, "UIPanelButtonTemplate")
SL.buy:SetSize(126, 22)
SL.buy:SetPoint("BOTTOMRIGHT", -8, 8)
SL.buy:SetText("Buy what's here")
SL.rows = {}

local ShopRefresh
local lastAlt = { link = nil, t = 0 }
function ns.ShopAdd(item, qty, from, quiet)
    if not db then return end
    qty = math.max(1, math.floor(tonumber(qty) or 1))
    local id, name
    if type(item) == "number" then
        id = item
    elseif type(item) == "string" then
        id = tonumber(item:match("item:(%d+)")) or tonumber(item:match("^%s*(%d+)%s*$"))
        if not id then
            name = item:gsub("^%s+", ""):gsub("%s+$", "")
            local _, link = GII(name)
            id = link and tonumber(link:match("item:(%d+)"))
        end
    end
    if id then name = GII(id) or name end
    if not id and (not name or name == "") then return end
    local list = ShopList()
    for _, e in ipairs(list) do
        local same = (id and e.id == id) or (not id and not e.id and e.name and name and e.name:lower() == name:lower())
        if same then
            if Done(e) then e.base, e.qty = Count(e.id), qty else e.qty = e.qty + qty end
            if not quiet then ns.P(("shopping list: %s now %d."):format(e.name or name or "?", e.qty)) end
            if ShopRefresh then ShopRefresh() end
            return e
        end
    end
    local e = { id = id, name = name, qty = qty, base = id and Count(id) or 0, t = time(), from = from }
    list[#list + 1] = e
    if not quiet then
        local _, link = id and GII(id)
        ns.P(("added %s x%d to your shopping list (/ushop)."):format(link or name or "?", qty))
    end
    if ShopRefresh then ShopRefresh() end
    return e
end
function ns.ShopTipLine(id)
    if not (db and id) then return end
    local T = db.treasurer
    local list = type(T.shopping) == "table" and T.shopping[CharKey()]
    if not list then return end
    for _, e in ipairs(list) do
        if e.id == id then
            return ("|cff33ccffUglyUI|r on your shopping list: %d / %d"):format(math.min(Got(e), e.qty), e.qty), Done(e)
        end
    end
end

-- "20 Heavy Leather", "Heavy Leather x20", "Heavy Leather 20", or a shift-clicked link
local function ParseLine(t)
    t = (t or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return end
    local n, rest = t:match("^(%d+)%s*[xX]?%s+(.+)$")
    if not n then rest, n = t:match("^(.-)%s*[xX]%s*(%d+)$") end
    if not n then rest, n = t:match("^(.-)%s+(%d+)$") end
    return rest or t, tonumber(n) or 1
end
SL.box:SetScript("OnEnterPressed", function(self)
    local what, n = ParseLine(self:GetText())
    if what then ns.ShopAdd(what, n, "typed") end
    self:SetText("")
    self:ClearFocus()
end)
SL.box:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
SL.box:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end)
SL.box:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
SL.box:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
-- shift-clicking an item while typing puts its link in the box
if ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if SL:IsShown() and SL.box:HasFocus() and type(link) == "string" then SL.box:Insert(link) end
    end)
end

local function BuyLeft(e)
    if not (e.id and AtVendor() and BuyMerchantItem) then return false end
    local i = FindMerch(e.id)
    if not i then return false end
    local _, price, stack, avail, ext = MerchInfo(i)
    if ext then ns.P((e.name or "that") .. " costs more than gold here - buy it in the vendor window.") return true end
    local left = e.qty - Got(e)
    if left <= 0 then return true end
    stack = (stack and stack > 0) and stack or 1
    if price and price > 0 and GetMoney() < price * math.ceil(left / stack) then ns.P("not enough gold for that.") return true end
    if stack > 1 then
        for k = 1, math.ceil(left / stack) do C_Timer.After((k - 1) * 0.2, function() if AtVendor() then BuyMerchantItem(i, 1) end end) end
    else
        local max = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)) or left
        if not max or max < 1 then max = left end
        local k = 0
        while left > 0 do
            local take = math.min(max, left)
            left = left - take
            C_Timer.After(k * 0.2, function() if AtVendor() then BuyMerchantItem(i, take) end end)
            k = k + 1
        end
    end
    return true
end

local function SRow(i)
    local r = SL.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, SL.child)
    r:SetSize(230, 22)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:EnableMouseWheel(true)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", 2, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
    r.name:SetPoint("RIGHT", -62, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.val:SetPoint("RIGHT", -2, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    r:SetScript("OnClick", function(self, button)
        local e = self.e
        if not e then return end
        if button == "RightButton" then
            local list = ShopList()
            for k = #list, 1, -1 do if list[k] == e then table.remove(list, k) end end
            ShopRefresh()
        elseif AHShown() and not AtVendor() then
            SearchBuyTab(e.name or (e.id and GII(e.id)), e.id)
        elseif AtVendor() then
            if not BuyLeft(e) then ns.P((e.name or "That") .. " isn't sold here.") end
        end
    end)
    r:SetScript("OnMouseWheel", function(self, delta)
        local e = self.e
        if not e then return end
        e.qty = math.max(1, e.qty + (IsShiftKeyDown() and 5 or 1) * delta)
        ShopRefresh()
    end)
    r:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.id then pcall(GameTooltip.SetItemByID, GameTooltip, e.id) else GameTooltip:AddLine(e.name or "?") end
        GameTooltip:AddLine(" ")
        if e.id then GameTooltip:AddLine(("Bought %d of %d  (in your bags: %d)"):format(math.min(Got(e), e.qty), e.qty, Count(e.id)), 0.6, 0.9, 1) end
        if AHShown() and not AtVendor() then GameTooltip:AddLine("Click: bring it up in the auction house.", 0.7, 0.7, 0.7, true)
        elseif AtVendor() then GameTooltip:AddLine("Click: buy what's left, if this vendor sells it.", 0.7, 0.7, 0.7, true) end
        GameTooltip:AddLine("Mouse wheel: how many (Shift: 5 at a time).  Right-click: remove.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    SL.rows[i] = r
    return r
end

ShopRefresh = function()
    if not (db and SL:IsShown()) then return end
    local list = ShopList()
    -- typed names the game didn't know yet: try again
    for _, e in ipairs(list) do
        if not e.id and e.name then
            local _, link = GII(e.name)
            local id = link and tonumber(link:match("item:(%d+)"))
            if id then e.id, e.base = id, Count(id) end
        end
    end
    local atV, atA = AtVendor(), AHShown()
    local n, total, left, canBuyHere = 0, 0, 0, false
    for i, e in ipairs(list) do
        n = i
        local r = SRow(i)
        r.e = e
        local got, done = math.min(Got(e), e.qty), Done(e)
        r.icon:SetTexture(e.id and (GetItemIcon and GetItemIcon(e.id) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id))) or "Interface\\Icons\\INV_Misc_QuestionMark")
        local nm = e.name or (e.id and GII(e.id)) or "?"
        e.name = e.name or (e.id and GII(e.id)) or nil
        if done then
            r.name:SetText("|cff33ff33" .. nm .. "  " .. e.qty .. "/" .. e.qty .. " - got it|r")
            r.val:SetText("")
            r:SetAlpha(0.6)
        else
            r.name:SetText(("%s  |cffaaaaaa%d/%d|r"):format(nm, got, e.qty))
            local p = e.id and ns.AHPrice and ns.AHPrice(e.id)
            local here = atV and e.id and FindMerch(e.id)
            if here then
                local _, price, stack = MerchInfo(here)
                p = (price and stack and stack > 0) and price / stack or price
                canBuyHere = true
            end
            r.val:SetText(here and "|cff33ff33here|r" or (p and Money(math.ceil(p * (e.qty - got))) or ""))
            if p then total = total + p * (e.qty - got) end
            left = left + 1
            r:SetAlpha(1)
        end
        r:Show()
    end
    for i = n + 1, #SL.rows do SL.rows[i]:Hide() end
    SL.child:SetHeight(math.max(10, n * 22))
    SL.total:SetText(n == 0 and "Empty. Type above, or Alt-click any item." or
        (("%d to get%s"):format(left, total > 0 and (" - about " .. Money(total)) or "")))
    SL.buy:SetShown(atV and canBuyHere)
    local br, bg, bb = ns.BorderRGB()
    if SL.SetBackdropBorderColor then SL:SetBackdropBorderColor(br, bg, bb, 0.9) end
end

SL.clear:SetScript("OnClick", function()
    local list = ShopList()
    for k = #list, 1, -1 do if Done(list[k]) then table.remove(list, k) end end
    ShopRefresh()
end)
SL.buy:SetScript("OnClick", function()
    for _, e in ipairs(ShopList()) do if not Done(e) then BuyLeft(e) end end
    C_Timer.After(1, ShopRefresh)
end)

local function PlaceShop()
    SL:ClearAllPoints()
    local p = db.treasurer.shopPoint
    if AtVendor() or AHShown() then
        local host = AtVendor() and MerchantFrame or ((AuctionHouseFrame and AuctionHouseFrame:IsShown() and AuctionHouseFrame) or AuctionFrame)
        if VP:IsShown() then SL:SetPoint("TOPLEFT", VP, "TOPRIGHT", 4, 0)
        elseif host then SL:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0) end
    elseif p then
        SL:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        SL:SetPoint("CENTER", UIParent, "CENTER", 260, 80)
    end
end
function ns.ShopToggle(on)
    if not db then return end
    if on == nil then on = not SL:IsShown() end
    if not on then SL:Hide() return end
    SL.closedHere = false
    PlaceShop()
    SL:Show()
    ShopRefresh()
end
ns.ShopRefresh = function() if SL:IsShown() then ShopRefresh() end end
-- at a shop: pop up while something's left
local function ShopAtShop()
    if not (db and db.treasurer.enabled and db.treasurer.shopAuto ~= false) or SL.closedHere then return end
    local any = false
    for _, e in ipairs(ShopList()) do if not Done(e) then any = true break end end
    if not any then return end
    PlaceShop()
    SL:Show()
    ShopRefresh()
end
ns.ShopAtShop = function() SL.closedHere = false ShopAtShop() end
ns.ShopLeaveShop = function() if SL:IsShown() and not (AtVendor() or AHShown()) then SL:Hide() end end

-- Alt-click any item (bags, vendor, auction house, chat links, loot...) to add one
if HandleModifiedItemClick then
    hooksecurefunc("HandleModifiedItemClick", function(link, itemLocation)
        if not (db and db.treasurer.enabled and db.treasurer.shopAlt ~= false) then return end
        if not (IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown()) then return end
        if type(link) ~= "string" or not link:find("item:%d+") then return end
        -- soulbound gear can't be bought anywhere: an Alt-click on it is you equipping it (Alt or a controller
        -- trigger set to Alt held), not shopping
        local okE, equipLoc = pcall(function() return select(9, GII(link)) end)
        local isGear = okE and type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
        if isGear then
            local bound = false
            if itemLocation and C_Item and C_Item.IsBound then
                local okB, b = pcall(C_Item.IsBound, itemLocation)
                bound = okB and b and true or false
            end
            local bind = select(14, GII(link))
            if bound or bind == 1 then return end
        end
        local now = GetTime()
        if lastAlt.link == link and now - lastAlt.t < 0.4 then return end
        lastAlt.link, lastAlt.t = link, now
        local e = ns.ShopAdd(link, 1, "alt")
        if e and isGear then e.altGearAt = time() end
    end)
end
-- you equipped something seconds after an Alt-click put it on the list: that click was equipping, take it off
do
    local eq = CreateFrame("Frame")
    pcall(eq.RegisterEvent, eq, "PLAYER_EQUIPMENT_CHANGED")
    eq:SetScript("OnEvent", function(_, _, slot)
        if not (db and db.treasurer.enabled) then return end
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if not id then return end
        local list = ShopList()
        for i = #list, 1, -1 do
            local e = list[i]
            if e.id == id and e.from == "alt" and e.altGearAt and time() - e.altGearAt <= 5 then
                table.remove(list, i)
                if ShopRefresh then ShopRefresh() end
                ns.P(("took %s off your shopping list - you equipped it."):format(e.name or "that"))
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Repair everything at vendors that can
---------------------------------------------------------------------------
local function AutoRepair(retry)
    if not (db.treasurer.enabled and db.treasurer.autoRepair) then return end
    if not (CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost and RepairAllItems) then return end
    local cost, need = GetRepairAllCost()
    if not need or not cost or cost <= 0 then return end
    if GetMoney() < cost then
        -- the junk sale may still be paying out: try once more after it
        if not retry then C_Timer.After(2.5, function() if MerchantFrame and MerchantFrame:IsShown() then ns.Guard("Treasurer", AutoRepair, true) end end)
        else ns.P(("not enough gold to repair everything (%s)."):format(Money(cost))) end
        return
    end
    RepairAllItems()
    ns.P(("repaired everything for %s."):format(Money(cost)))
end

---------------------------------------------------------------------------
-- Tooltip line
---------------------------------------------------------------------------
local function Ago(sec)
    if sec < 3600 then return "just now" elseif sec < 86400 then return math.floor(sec / 3600) .. "h ago" end
    return math.floor(sec / 86400) .. "d ago"
end
-- why there's no price, for things that could be sold at all
local function NoPrice(tip, id)
    local looked = db.treasurer.empty[id]
    if looked then return ("nobody's selling |cff888888(%s)|r"):format(Ago(Now() - looked)) end
    local name, _, _, _, _, _, _, _, _, _, _, classID, _, bind = GII(id)
    if not name or classID == 12 or bind == 1 or bind == 4 or ns.IsToolItem(id) then return end
    for i = 2, 7 do   -- already soulbound
        local line = tip.GetName and tip:GetName() and _G[tip:GetName() .. "TextLeft" .. i]
        local t = line and ns.Known(line:GetText())
        if t and (t == ITEM_SOULBOUND or t == ITEM_BIND_QUEST or t == ITEM_CONJURED) then return end
    end
    return "|cff888888not scanned yet|r"
end
local function AddTip(tip)
    if not (db and db.treasurer.enabled and db.treasurer.tooltip) or not tip.GetItem then return end
    local _, link = tip:GetItem()
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    local shopLine, shopDone = ns.ShopTipLine and ns.ShopTipLine(id)
    if shopLine then
        if shopDone then tip:AddLine(shopLine, 0.2, 1, 0.2) else tip:AddLine(shopLine, 1, 1, 1) end
    end
    local p, age, stale = ns.AHPrice(id)
    if not p then
        local why = NoPrice(tip, id)
        if why then tip:AddDoubleLine("|cff33ccffUglyUI|r Auction", why, 1, 1, 1, 1, 1, 1) end
        if why or shopLine then tip:Show() end
        return
    end
    local none = db.treasurer.empty[id]   -- a later scan found none of them up
    none = none and Now() - none < age and ", none up " .. Ago(Now() - none) or ""
    tip:AddDoubleLine("|cff33ccffUglyUI|r Auction", (ns.AHRough(id) and "from " or "") .. ("%s%s |cff888888(%s%s)|r"):format(stale and "|cffaaaaaa" or "", Money(p), Ago(age), none), 1, 1, 1, 1, 1, 1)
    tip:Show()
end
local function HookTips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
            if tip == GameTooltip or tip == ItemRefTooltip then ns.Guard("Treasurer", AddTip, tip) end
        end)
    else
        for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tip and tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self) ns.Guard("Treasurer", AddTip, self) end) end
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg1, ...)
    if not (db and db.treasurer.enabled) then return end
    if event == "AUCTION_HOUSE_SHOW" then
        C_Timer.After(0.2, function() ns.Guard("Treasurer", ShowPanel) end)
        C_Timer.After(0.6, function() ns.Guard("Treasurer", ns.TreasurerRecentShow) end)
        C_Timer.After(0.9, function() ns.Guard("Treasurer", ns.ShopAtShop) end)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        C_Timer.After(0.1, function() ns.Guard("Treasurer", ns.ShopLeaveShop) end)
        if not (MerchantFrame and MerchantFrame:IsShown()) then VP:Hide() end
        scan.running, scan.waiting = false, nil
        crate.running = false
        outl.running, outl.sent, outl.cur = false, nil, nil
        writ.running, writ.sent, writ.paused = false, nil, false
        P:Hide()
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        if scan.running and not Modern() then ns.Guard("Treasurer", AH.LegacyResults) end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if barg.running and not barg.paused then ns.Guard("Treasurer", BargainResults, event, arg1) end
        if crate.running then ns.Guard("Treasurer", CrateResults, event, arg1) end
        if outl.running then ns.Guard("Treasurer", OutlierResults, event, arg1) end
        if writ.running then ns.Guard("Treasurer", WritResults, event, arg1) end
        if pickAfterSearch then ns.Guard("Treasurer", PickFromSearch) end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if scan.running then ns.Guard("Treasurer", AH.ModernResults, event, arg1) end
        if crate.running then ns.Guard("Treasurer", CrateResults, event, arg1) end
        if outl.running then ns.Guard("Treasurer", OutlierResults, event, arg1) end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if busySince and ns.DebugNote then ns.DebugNote(("Treasurer: AH ready again after %.0fs"):format(GetTime() - busySince)) end
        busySince = nil
        if P:IsShown() then ns.Guard("Treasurer", RefreshPanel) end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        if waitPost then ns.Guard("Treasurer", PostConfirmed, event) end
    elseif event == "AUCTION_MULTISELL_UPDATE" then
        if ns.DebugNote and waitPost then ns.DebugNote("Treasurer: AUCTION_MULTISELL_UPDATE " .. tostring(arg1)) end
    elseif event == "CHAT_MSG_SYSTEM" then
        if waitPost and arg1 and ERR_AUCTION_STARTED and arg1 == ERR_AUCTION_STARTED then ns.Guard("Treasurer", PostConfirmed, "chat: " .. arg1) end
    elseif event == "AUCTION_HOUSE_POST_ERROR" then
        if waitPost then ns.Guard("Treasurer", PostFailed, "the auction house refused it") end
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        BackOff(60, "message dropped")
        if barg.running then ns.Guard("Treasurer", PauseBargains, 60, "request dropped") end
        if crate.running then ns.Guard("Treasurer", PauseCrates, 60, "request dropped") end
        if outl.running then ns.Guard("Treasurer", PauseOutliers, 60, "request dropped") end
        if writ.running then ns.Guard("Treasurer", PauseWrits, 60, "request dropped") end
        if waitPost then ns.Guard("Treasurer", PostFailed, "the auction house was busy - waiting a minute") end
    elseif event == "AUCTION_HOUSE_POST_WARNING" then
        if ns.DebugNote then ns.DebugNote("Treasurer: AUCTION_HOUSE_POST_WARNING for " .. tostring(waitPost and waitPost.e.name)) end
        if waitPost and not waitPost.assisted then
            -- the AH is asking "are you sure?" and holds everything until it gets an answer
            local w = waitPost
            w.warned, w.t = true, GetTime()
            Confirm.text:SetText(("|cffffd200The auction house wants you to confirm|r %s at %s each - that price looks unusual to it. "
                .. "Post it, or cancel?"):format(w.e.name, Money(w.unit)))
            Confirm:ClearAllPoints()
            Confirm:SetPoint("BOTTOMLEFT", P, "BOTTOMLEFT", 10, 70)
            Confirm:Show()
            local mine = w
            -- never leave it hanging: no answer in 20 seconds = cancel
            C_Timer.After(20, function() if waitPost == mine and mine.warned then ns.Guard("Treasurer", PostFailed, "not confirmed", true) end end)
        end
    elseif event == "UI_ERROR_MESSAGE" then
        -- (type, message) on newer clients, (message) on older ones
        local msg2 = ...
        local m = type(msg2) == "string" and msg2 or tostring(arg1)
        if m:lower():find("too fast") or m:lower():find("too many") then BackOff(60, m) end
        if waitPost and GetTime() - waitPost.t < 4 then ns.Guard("Treasurer", PostFailed, type(msg2) == "string" and msg2 or tostring(arg1)) end
    elseif event == "MERCHANT_SHOW" then
        C_Timer.After(0.3, function() ns.Guard("Treasurer", SellJunk) end)
        C_Timer.After(0.2, function() ns.Guard("Treasurer", AutoRepair) end)
        C_Timer.After(0.8, function() ns.Guard("Treasurer", VendorShow) end)   -- after the junk sale
        C_Timer.After(1.0, function() ns.Guard("Treasurer", ns.ShopAtShop) end)
    elseif event == "MERCHANT_CLOSED" then
        VP:Hide()
        C_Timer.After(0.1, function() ns.Guard("Treasurer", ns.ShopLeaveShop) end)
    elseif event == "BAG_UPDATE_DELAYED" then
        ns.Guard("Treasurer", PruneMarks)
        if VP:IsShown() and not VP.selling and not VP.closed then ns.Guard("Treasurer", VendorRefresh) end
        ns.Guard("Treasurer", ns.ShopRefresh)
        if P:IsShown() and not scan.running then ns.Guard("Treasurer", RefreshPanel) end
        if MP:IsShown() then ns.Guard("Treasurer", ns.TreasurerMail) end
    elseif event == "MAIL_INBOX_UPDATE" then
        ns.Guard("Treasurer", CheckInbox)
        ns.Guard("Treasurer", MailGold)
    elseif event == "MAIL_SEND_SUCCESS" and MP.sending then
        ns.P(("sent %d item%s to %s."):format(MP.sending.n, MP.sending.n == 1 and "" or "s", MP.sending.alt))
        MP.sending = nil
        C_Timer.After(0.3, function() ns.Guard("Treasurer", ns.TreasurerMail) end)
    elseif event == "MAIL_SHOW" or event == "MAIL_SEND_SUCCESS" then
        if event == "MAIL_SHOW" then MG.session = { start = GetMoney() } MG.taking = nil end
        C_Timer.After(0.3, function() ns.Guard("Treasurer", ns.TreasurerMail) end)
        C_Timer.After(0.4, function() ns.Guard("Treasurer", MailGold) end)
    elseif event == "MAIL_CLOSED" then
        MP:Hide()
        MG:Hide()
        MG.taking = nil
    end
end)

function M.init()
    db = ns.GetDB()
    db.treasurer.prices = type(db.treasurer.prices) == "table" and db.treasurer.prices or {}
    db.treasurer.typical = type(db.treasurer.typical) == "table" and db.treasurer.typical or {}
    db.treasurer.bankAlt = type(db.treasurer.bankAlt) == "table" and db.treasurer.bankAlt or {}
    for _, k in ipairs({ "empty", "tries", "pending", "mailSeen", "bad", "allow", "flips", "noMail", "okPost", "writZones", "writPrices" }) do
        db.treasurer[k] = type(db.treasurer[k]) == "table" and db.treasurer[k] or {}
    end
    -- one-time cleanup: an earlier version counted unanswered searches as "none listed"
    -- less cautious "auction or vendor" call: 5% better than vendor is enough (once)
    if not db.treasurer.gain5 then
        if (db.treasurer.minGain or 20) == 20 then db.treasurer.minGain = 5 end
        db.treasurer.gain5 = true
    end
    -- half-second gap between posts (once; you can raise it on the Treasurer tab)
    if not db.treasurer.halfSecond then
        db.treasurer.postGap = 0.5
        db.treasurer.halfSecond = true
    end
    -- the scrolls weren't the AH's fault - clear the marks from before we knew (once)
    if not db.treasurer.scrollsCleared then
        wipe(db.treasurer.bad)
        db.treasurer.scrollsCleared = true
    end
    -- switch existing setups to direct posting with a 3-second gap (once)
    if not db.treasurer.directDefault then
        db.treasurer.sellTab = false
        if (db.treasurer.postGap or 10) == 10 then db.treasurer.postGap = 3 end
        db.treasurer.directDefault = true
    end
    if not db.treasurer.bargain50 then
        if (db.treasurer.bargainMin or 5) == 5 then db.treasurer.bargainMin = 50 end
        db.treasurer.bargain50 = true
    end
    if not db.treasurer.tradeOff then db.treasurer.sendTrade = false db.treasurer.tradeOff = true end
    if not db.treasurer.emptyFixed then wipe(db.treasurer.empty) db.treasurer.emptyFixed = true end
    -- gear prices could have been taken from the item searched before it: forget them once, the next scan redoes them
    if not db.treasurer.gearPricesFixed then
        local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if inst then
            for id in pairs(db.treasurer.prices) do
                local ok, _, _, _, _, _, classID = pcall(inst, id)
                if ok and (classID == 2 or classID == 4) then db.treasurer.prices[id] = nil db.treasurer.empty[id] = nil end
            end
        end
        db.treasurer.gearPricesFixed = true
    end
    -- one-time cleanup: an earlier version recorded posts that never happened; keep only the last day's real one
    if not db.treasurer.pendingFixed then
        for name, pend in pairs(db.treasurer.pending) do
            for j = #pend, 1, -1 do if (pend[j].t or 0) < 1795070890 then table.remove(pend, j) end end
            if #pend == 0 then db.treasurer.pending[name] = nil end
        end
        db.treasurer.pendingFixed = true
    end
    for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
                         "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "MERCHANT_SHOW", "MERCHANT_CLOSED",
                         "BAG_UPDATE_DELAYED", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_INBOX_UPDATE",
                         "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_MULTISELL_UPDATE", "CHAT_MSG_SYSTEM", "AUCTION_HOUSE_POST_ERROR",
                         "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_POST_WARNING", "UI_ERROR_MESSAGE",
                         "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
                         "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    HookTips()
    HookPosts()
    SLASH_UGLYUISHOP1 = "/ushop"
    SlashCmdList.UGLYUISHOP = function(msg)
        local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
        if cmd and cmd:lower() == "add" and rest ~= "" then
            local what, n = ParseLine(rest)
            ns.ShopAdd(what, n, "typed")
        elseif cmd and cmd:lower() == "clear" then
            local list = ShopList()
            for k = #list, 1, -1 do list[k] = nil end
            ns.P("shopping list cleared.")
            ns.ShopRefresh()
        else
            ns.ShopToggle()
        end
    end
    SLASH_UGLYUITREASURER1 = "/utreasurer"
    SLASH_UGLYUITREASURER2 = "/uah"
    SlashCmdList.UGLYUITREASURER = function() if AHFrame() and AHFrame():IsShown() then ShowPanel() else ns.P("open the auction house first.") end end
end

function M.apply()
    db = ns.GetDB()
    if not db.treasurer.enabled then P:Hide() end
    local f = AHFrame()
    if f and f:IsShown() then
        SkinAH(f)
        if tab then tab:SetShown(Docked()) end
        if P:IsShown() then PlacePanel() RefreshPanel() end
        StyleTabs()
    end
end
