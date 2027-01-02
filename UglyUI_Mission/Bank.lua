-- UglyUI Missions - bank run: one lap for the character who does your selling. Mailbox, price, post, vendor, gold home,
-- skipping whatever there's nothing to do for. The Treasurer does the work (ns.TreasurerTodo says what's left); this only
-- says what's next. Every post and every mail is still your click. Works on any character; "gold home" is for the bank alt.
-- Savings goal: db.mission.save = { goal = copper }, all your characters together.

local ns = UglyUI
if not ns then return end
local B = ns.MissionBrain
if not B then return end
local N, K, Money = B.N, B.KINDS, B.Money

local function DB() return ns.GetDB() end
local function Cur() local c = B.Char().mission return c and c.kind == "bank" and c or nil end
local function Shown(f) return f and f.IsShown and f:IsShown() and true or false end
local function AtMail() return Shown(MailFrame) end
local function AtAH() return Shown(AuctionHouseFrame) or Shown(AuctionFrame) end
local function AtVendor() return Shown(MerchantFrame) end
local function Gold() return N(GetMoney and GetMoney()) or 0 end

---------------------------------------------------------------------------
-- What's left to do
---------------------------------------------------------------------------
local loaded = false   -- the mailbox has shown us its list since you opened it
local function CountMail()
    if not (AtMail() and loaded and GetInboxNumItems and GetInboxHeaderInfo) then return end
    local shown, total = GetInboxNumItems()
    shown, total = N(shown) or 0, N(total) or 0
    local left = math.max(0, total - shown)
    for i = 1, shown do
        local _, _, _, _, money, cod, _, items = GetInboxHeaderInfo(i)
        if (N(cod) or 0) == 0 and ((N(money) or 0) > 0 or (N(items) or 0) > 0) then left = left + 1 end
    end
    B.Char().mailLeft = left
end

local STEPS = { "mail", "scan", "post", "vendor", "home" }
-- { key = { need = still to do?, text = the line, ... } }
local function Look(c)
    CountMail()
    local t = ns.TreasurerTodo and ns.TreasurerTodo() or nil
    local ch, out = B.Char(), {}
    local left = ch.mailLeft or 0
    local free = B.FreeSlots()
    local new = HasNewMail and ns.Truthy(HasNewMail()) or false
    out.mail = { need = (left > 0 or (new and not (AtMail() and loaded))) and free > 0, n = left,
        text = left > 0 and ("Empty the mailbox (%d left)"):format(left) or new and "Empty the mailbox (new mail)" or "Empty the mailbox", stuck = left > 0 and free == 0 }
    t = t or { scan = 0, post = 0, postVal = 0, vendor = 0, vendorVal = 0 }
    out.scan = { need = t.scan > 0, text = t.scan > 0 and ("Price %d item%s"):format(t.scan, t.scan == 1 and "" or "s") or "Price what's in your bags" }
    out.post = { need = t.post > 0, text = t.post > 0 and ("Post %d item%s (about %s)"):format(t.post, t.post == 1 and "" or "s", Money(t.postVal)) or "Post your auctions" }
    out.vendor = { need = t.vendor > 0, text = t.vendor > 0 and ("Vendor %d item%s (%s)"):format(t.vendor, t.vendor == 1 and "" or "s", Money(t.vendorVal)) or "Vendor the rest" }
    local who, amount = nil, 0
    if ns.TreasurerHome then who, amount = ns.TreasurerHome() end
    if who then
        out.home = { need = amount >= 10000, who = who, amount = amount,
            text = amount >= 10000 and ("Send %s to %s"):format(Money(amount), who) or "Send gold to " .. who }
    end
    for k, s in pairs(out) do if c and c.ticks and c.ticks[k] then s.need, s.off = false, true end end
    if out.mail.stuck and not out.mail.off then   -- bags full and nothing else to do about it
        local other
        for k, s in pairs(out) do if k ~= "mail" and k ~= "home" and s.need then other = true end end
        if not other then out.mail.need = true end
    end
    return out
end

local function Savings()
    local S = DB().mission and DB().mission.save
    if type(S) ~= "table" or (S.goal or 0) <= 0 then return end
    local sum, me = Gold() + (S.way or 0), UnitName("player") or "?"   -- way = sent home, still in the mail
    for who, a in pairs(DB().bags and type(DB().bags.alts) == "table" and DB().bags.alts or {}) do
        if who:match("^([^-]+)") ~= me and type(a) == "table" then sum = sum + (a.gold or 0) end
    end
    return sum, S.goal, S
end

---------------------------------------------------------------------------
-- Where the mailbox, the auctioneer and the vendor are: wherever you last opened one in this zone
---------------------------------------------------------------------------
local function Saw(kind)
    local map, x, y = B.Me()
    if not (map and x and y) then return end   -- some cities don't say where you are
    local M = DB().mission
    M.places = type(M.places) == "table" and M.places or {}
    M.places[kind] = M.places[kind] or {}
    M.places[kind][map] = { x, y }
end
local function SpotOf(kind)
    local map, x = B.Me()
    local p = map and x and DB().mission.places and DB().mission.places[kind]
    p = p and p[map]
    return p and { map = map, mx = p[1], my = p[2] } or nil
end

local GO = {
    mail   = { at = AtMail,   place = "mail",   go = "GO TO A MAILBOX",         here = "EMPTY YOUR MAILBOX", hint = "'Take all gold' on top of the window, then open the rest for the items." },
    scan   = { at = AtAH,     place = "ah",     go = "GO TO THE AUCTION HOUSE", here = "SCAN YOUR BAGS",     hint = "Treasurer tab, 'Scan my bags'. It takes its time so you don't get locked out." },
    post   = { at = AtAH,     place = "ah",     go = "GO TO THE AUCTION HOUSE", here = "POST YOUR AUCTIONS", hint = "Treasurer tab: the button at the bottom does the next one. Right-click an item to keep it or change the call." },
    vendor = { at = AtVendor, place = "vendor", go = "GO TO A VENDOR",          here = "SELL THE REST",      hint = "These aren't worth an auction. The list next to the vendor window sells them." },
    home   = { at = AtMail,   place = "mail",   go = "GO TO A MAILBOX",         here = "SEND THE GOLD HOME", hint = "Click the 'Send ...' line to fill in the mail, check it, then press Send yourself." },
}

local function Step(c)
    local look = Look(c)
    local key
    for _, k in ipairs(STEPS) do if look[k] and look[k].need then key = k break end end
    key = key or "mail"
    local g = GO[key]
    local open = g.at()
    local s = { key = "bank_" .. key, icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", radius = 8, todo = {}, go = g.go, goSub = look[key].text,
        here = open and g.here or g.go, hereSub = look[key].text, hint = open and g.hint or "Nothing to do for a line? Click it to skip it." }
    if not open then
        s.spot = SpotOf(g.place)
        if s.spot then s.goSub = "FOR " .. g.go:gsub("^GO TO %a+ ", ""):lower() end   -- reads "GO TO THE MAILBOX"
    end
    if look.mail.stuck then s.warn = "Your bags are full: sell or post some, then get the rest of your mail." end
    local rows = {}
    for _, k in ipairs(STEPS) do
        if look[k] then
            rows[#rows + 1] = k
            s.todo[#s.todo + 1] = { look[k].text, not look[k].need }
        end
    end
    s.click = function(i)
        local k = rows[i]
        if not k then return end
        if k == "home" and AtMail() and look.home.need then ns.TreasurerSendHome() return end
        c.ticks[k] = not c.ticks[k] or nil
    end
    return s
end

local function Done(c)
    local look, n, all = Look(c), 0, 0
    for _, k in ipairs(STEPS) do if look[k] then all = all + 1 if not look[k].need then n = n + 1 end end end
    return n, all
end

K.bank = {
    name = "Bank run", icon = "Interface\\Icons\\INV_Misc_Coin_17", color = { 0.45, 0.9, 0.75 },
    desc = "For your bank alt (or anyone with stuff to sell): mail, price it, post it, vendor the rest, send the gold home. Skips what there's nothing to do for. Can keep a savings goal across all your characters.",
    goals = function()
        local _, goal = Savings()
        local out = { { "Just the run", {} } }
        for _, g in ipairs({ 50, 100, 250, 500, 1000 }) do out[#out + 1] = { "Save up " .. g .. "g", { save = g * 10000 } } end
        if goal then out[1][1] = "Run (saving " .. math.floor(goal / 10000) .. "g)" out[#out + 1] = { "Drop the goal", { save = 0 } } end
        return out
    end,
    start = function(c)
        if c.save then DB().mission.save = c.save > 0 and { goal = c.save } or nil end
        c.ticks, c.got, c.vend, c.posted, c.nPosted, c.sent = {}, 0, 0, 0, 0, 0
    end,
    title = function() return "BANK RUN" end,
    step = Step,
    progress = function(c)
        local n, all = Done(c)
        local sum, goal, S = Savings()
        if sum then
            if sum >= goal and not S.told then
                S.told = true
                ns.P(("|cff66ff66savings goal reached:|r %s across your characters."):format(Money(sum)))
                if ns.MissionSplash then ns.MissionSplash("YOU SAVED UP " .. Money(goal), "all your characters together", K.bank.color, true) end
            end
            return { frac = math.min(1, sum / goal), left = Money(sum), right = Money(goal), text = ("saved - %d of %d done"):format(n, all), done = n >= all }
        end
        return { frac = n / all, left = n, right = all, text = n .. " of " .. all .. " done", done = n >= all }
    end,
    finished = function() return "BANK RUN DONE!" end,
    after = function(c)
        local t = {}
        if c.got > 0 then t[#t + 1] = Money(c.got) .. " from the mail" end
        if c.nPosted > 0 then t[#t + 1] = ("%d posted for about %s"):format(c.nPosted, Money(c.posted)) end
        if c.vend > 0 then t[#t + 1] = Money(c.vend) .. " from vendors" end
        if c.sent > 0 then t[#t + 1] = Money(c.sent) .. " sent home" end
        if #t > 0 then ns.P("this run: " .. table.concat(t, ", ") .. ".") end
        if c.nPosted > 0 and ns.TreasurerHours then ns.P(("these auctions are up for %d hours."):format(ns.TreasurerHours())) end
    end,
}
for i, k in ipairs(B.ORDER) do if k == "town" then table.insert(B.ORDER, i + 1, "bank") break end end

-- the Treasurer says so when a post went through
function ns.BankPosted(worth)
    local c = Cur()
    if c then c.nPosted, c.posted = (c.nPosted or 0) + 1, (c.posted or 0) + (worth or 0) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev, cash = CreateFrame("Frame"), nil
ev:SetScript("OnEvent", function(_, e, a1)
    if e == "PLAYER_ENTERING_WORLD" then
        cash = Gold()
        if a1 ~= true then return end
        C_Timer.After(7, function()   -- logged into your bank alt with something to do: start by itself
            local M = DB() and DB().mission
            if not M or M.enabled == false or M.bankAuto == false or B.Char().mission or not (ns.TreasurerIsBank and ns.TreasurerIsBank()) then return end
            local n, all = Done()
            if n < all then ns.MissionStart("bank", {}) end
        end)
    elseif e == "MAIL_SHOW" then loaded = false Saw("mail")
    elseif e == "MAIL_INBOX_UPDATE" then loaded = true
    elseif e == "MAIL_CLOSED" then loaded = false
    elseif e == "AUCTION_HOUSE_SHOW" then Saw("ah")
    elseif e == "MERCHANT_SHOW" then Saw("vendor")
    elseif e == "PLAYER_MONEY" then
        local now, c = Gold(), Cur()
        if c and cash then
            local d = now - cash
            if d > 0 and AtMail() then c.got = (c.got or 0) + d
            elseif d > 0 and AtVendor() then c.vend = (c.vend or 0) + d
            elseif d < -100 and AtMail() then c.sent = (c.sent or 0) - d end
        end
        local S = DB().mission and DB().mission.save
        if type(S) == "table" and cash and AtMail() and ns.TreasurerIsBank then
            local d = now - cash
            if ns.TreasurerIsBank() then if d < -5000 then S.way = (S.way or 0) - d end   -- postage is less than that
            elseif d > 0 and S.way then S.way = math.max(0, S.way - d) end
        end
        cash = now
    end
    if e ~= "PLAYER_MONEY" and Cur() then ns.MissionRefresh() end
end)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "AUCTION_HOUSE_SHOW", "MERCHANT_SHOW", "PLAYER_MONEY" }) do
    pcall(ev.RegisterEvent, ev, e)
end
