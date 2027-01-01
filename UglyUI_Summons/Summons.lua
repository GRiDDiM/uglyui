-- UglyUI - Ugly Summons: Warlocks who summon people to where they're standing, and the people who want to go there.
-- Get a ride: every open Warlock, where to, what it costs, and how long you'd travel yourself. Ask with one click.
-- Give rides: your price (free is fine), who's asking, and one Summon button that targets them and starts the ritual.
-- The ritual takes the Warlock and two more people in the group, so passengers and passers-by can offer to help click.
-- The gold is always traded by hand: this never touches a trade. /usummon

local ns = UglyUI
if not (ns and ns.Net and ns.BoardAdd) then return end
local Net, UI = ns.Net, ns.BoardUI
local KIND, RITUAL, SHARD = "summon", 698, 6265
local ICON = "Interface\\Icons\\Spell_Shadow_Twilight"
local WAIT, KEEP = 90, 1800   -- seconds a passenger waits for an answer; how long an accepted one stays in the list
local M = { key = "summons", defaults = { enabled = true, price = 10000, bar = true } }
ns.RegisterModule(M)
local function S() return ns.Sub("summons") end
local _, CLASS = UnitClass("player")

local function RitualName()
    local ok, name = pcall(ns.SpellInfo, RITUAL)
    if ok and type(name) == "table" then name = name.name end
    return ok and type(name) == "string" and name or "Ritual of Summoning"
end
local function Knows()
    if CLASS ~= "WARLOCK" then return false, "Only Warlocks can summon people. The other tab finds you one." end
    local f = IsPlayerSpell or IsSpellKnown
    if f and not ns.Truthy(f(RITUAL)) and not (IsSpellKnown and ns.Truthy(IsSpellKnown(RITUAL))) then
        return false, "You learn " .. RitualName() .. " from your Warlock trainer at level 20."
    end
    return true
end
local function Shards()
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    return f and tonumber(ns.Known(f(SHARD))) or 0
end

---------------------------------------------------------------------------
-- the Warlock's side
---------------------------------------------------------------------------
local jobs = {}   -- { who, sender, kind = "R" ride / "H" helper, t, st = "new" / "yes" / "sent" / "here", price, level, class }
local needHelp = false
local UpdateBar
local function Job(who) for i, j in ipairs(jobs) do if Net.Same(j.who, who) then return j, i end end end
local function Drop(who) local _, i = Job(who) if i then table.remove(jobs, i) end Net.Changed(KIND) UpdateBar() end
local function InGroup(who) return Net.GroupUnit(who) end
local function GroupSize() return GetNumGroupMembers and tonumber(ns.Known(GetNumGroupMembers())) or 0 end
-- group members standing with you (you not counted)
local function Helpers()
    local n = 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists(u) and not ns.Truthy(UnitIsUnit(u, "player")) and UnitInRange and ns.Truthy((UnitInRange(u))) then n = n + 1 end
    end
    return n
end
local function Yes(j)
    if j.st ~= "new" then return end
    if GroupSize() >= 5 and not (IsInRaid and IsInRaid()) then ns.P("your group is full. Finish a ride first, or make it a raid.") return end
    j.st, j.at = "yes", GetTime()
    Net.Tell(j.sender, KIND, "Y")
    if not InGroup(j.who) then UI.Invite(j.sender) end
    UpdateBar()
end
local function No(j, why)
    Net.Tell(j.sender, KIND, "N", why or "no")
    Drop(j.who)
end
local function Done(j)
    Net.Tell(j.sender, KIND, "D")
    Drop(j.who)
end

local function Open(on)
    if not on then
        for i = #jobs, 1, -1 do if jobs[i].st == "new" then No(jobs[i], "closed") end end
        Net.Close(KIND)
        UpdateBar()
        return
    end
    local ok, why = Knows()
    if not ok then ns.P(why) return end
    Net.Open(KIND, {
        fields = function() return ("%d|%d|%d"):format(S().price or 0, needHelp and 1 or 0, #jobs) end,
        busy = function() return Shards() == 0 or ns.Truthy(UnitIsDeadOrGhost("player")) end,
    })
    ns.P(("you're open: people can ask for a ride to %s. %d soul shard%s."):format(Net.Place(Net.Mine()), Shards(), Shards() == 1 and "" or "s"))
    UpdateBar()
end

---------------------------------------------------------------------------
-- the Summon button: a little bar of its own (a secure button must not sit in a window you open and close in a fight)
---------------------------------------------------------------------------
local Bar, barFor
local function BuildBar()
    if Bar or InCombatLockdown() then return end
    Bar = CreateFrame("Frame", "UglyUISummonBar", UIParent)
    Bar:SetSize(236, 62)
    Bar:SetFrameStrata("HIGH")
    Bar:SetClampedToScreen(true)
    Bar:SetMovable(true)
    Bar:EnableMouse(true)
    Bar:RegisterForDrag("LeftButton")
    local p = S().pos
    if type(p) == "table" and p[1] then Bar:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else Bar:SetPoint("CENTER", 0, -170) end
    Bar:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    Bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint()
        S().pos = { a, b, x, y }
    end)
    Bar.edge = Bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    Bar.edge:SetAllPoints()
    Bar.bg = Bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    Bar.bg:SetPoint("TOPLEFT", 1, -1)
    Bar.bg:SetPoint("BOTTOMRIGHT", -1, 1)
    Bar.bg:SetColorTexture(0.03, 0.03, 0.05, 0.92)
    Bar.sub = UI.Text(Bar, 8, -42, 220)
    Bar.go = CreateFrame("Button", "UglyUISummonGo", Bar, "SecureActionButtonTemplate")
    Bar.go:SetSize(220, 32)
    Bar.go:SetPoint("TOPLEFT", 8, -7)
    Bar.go:RegisterForClicks("AnyUp", "AnyDown")   -- it fires on whichever one your key settings use
    Bar.go:SetAttribute("type", "macro")
    Bar.go.bg = Bar.go:CreateTexture(nil, "BACKGROUND")
    Bar.go.bg:SetAllPoints()
    Bar.go.icon = Bar.go:CreateTexture(nil, "ARTWORK")
    Bar.go.icon:SetSize(26, 26)
    Bar.go.icon:SetPoint("LEFT", 3, 0)
    Bar.go.icon:SetTexture(ICON)
    Bar.go.t = Bar.go:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Bar.go.t:SetPoint("LEFT", Bar.go.icon, "RIGHT", 7, 0)
    Bar.go.t:SetPoint("RIGHT", -4, 0)
    Bar.go.t:SetJustifyH("LEFT")
    Bar.go.t:SetWordWrap(false)
    local hl = Bar.go:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    Bar:Hide()
    if RegisterStateDriver then RegisterStateDriver(Bar, "visibility", "hide") end
end
function UpdateBar()
    if InCombatLockdown() then return end   -- it's hidden in a fight; REGEN_ENABLED does this again
    local job, unit
    if Net.IsOpen(KIND) and S().bar ~= false then
        for _, st in ipairs({ "yes", "sent" }) do   -- people who haven't been summoned yet go first
            for _, j in ipairs(jobs) do
                local u = not job and j.kind == "R" and j.st == st and InGroup(j.who)
                if u then job, unit = j, u end
            end
        end
    end
    if job and not Bar then BuildBar() end
    if not Bar then return end
    local want = job and "[combat] hide; show" or "hide"
    if job then
        Bar.go:SetAttribute("macrotext", ("/target [@%s]\n/cast %s"):format(unit, RitualName()))
        Bar.go.t:SetText("Summon " .. job.who .. (job.st == "sent" and " again" or ""))
        local r, g, b = ns.BorderRGB()
        Bar.edge:SetColorTexture(r, g, b, 0.95)
        Bar.go.bg:SetColorTexture(r * 0.45, g * 0.45, b * 0.45, 1)
        local h = Helpers()
        Bar.sub:SetText(Shards() == 0 and "|cffff5555No soul shards left.|r" or h >= 2 and "|cff66ff66Two helpers here.|r Everyone clicks the portal."
            or ("|cffffb347%d of 2 helpers here.|r The ritual needs two more people."):format(h))
    end
    barFor = job
    if Bar.want ~= want then
        Bar.want = want
        if RegisterStateDriver then RegisterStateDriver(Bar, "visibility", want) elseif job then Bar:Show() else Bar:Hide() end
    end
end

---------------------------------------------------------------------------
-- the passenger's side
---------------------------------------------------------------------------
local ride   -- { who, sender, price, place, e, st = "ask" / "yes" / "cast" / "here", t, far, kind }
local function Say(text) ns.P(text) Net.Changed(KIND) end
local function EndRide() ride = nil Net.Changed(KIND) end
local function AskRide(e, kind)
    if ride and ride.st ~= "here" then ns.P(("you already asked %s. Cancel that first."):format(ride.who)) return end
    local d = Net.Yards(e)
    ride = { who = e.who, sender = e.sender, price = tonumber(e.f[1]) or 0, place = Net.Place(e), e = { map = e.map, x = e.x, y = e.y, place = e.place },
             st = "ask", t = GetTime(), far = not d or d > 250, kind = kind }
    Net.Tell(e.sender, KIND, kind, ride.price, UnitLevel("player") or 0, CLASS)
    Say(kind == "H" and ("offered %s a hand with the portal."):format(e.who) or ("asked %s for a ride to %s (%s)."):format(e.who, ride.place, Net.Money(ride.price)))
end
local function CancelRide()
    if not ride then return end
    Net.Tell(ride.sender, KIND, "C")
    EndRide()
end
local function Landed()
    ride.st = "here"
    Net.Tell(ride.sender, KIND, "L")
    if ride.price > 0 then
        ns.BoardAsk(KIND, "find", { text = ("You're at %s!\n\nPay %s %s: open a trade with them and type it in."):format(ride.place, ride.who, Net.Money(ride.price)), yes = "Got it", no = "Later" })
    else Say(("you're at %s. That one was free, so say thanks to %s."):format(ride.place, ride.who)) end
    Net.Changed(KIND)
end

local WHY = { no = "can't take you right now", closed = "just closed up", full = "has a full list right now", slow = "didn't answer" }
Net.Register(KIND, {
    msg = function(cmd, f, sender, who)
        if cmd == "R" or cmd == "H" then
            if not Net.IsOpen(KIND) then Net.Tell(sender, KIND, "N", "closed") return end
            if Job(who) then return end
            if #jobs >= 12 then Net.Tell(sender, KIND, "N", "full") return end
            local j = { who = who, sender = sender, kind = cmd, t = GetTime(), st = "new", price = S().price or 0, level = tonumber(f[6]) or 0, class = f[7] }
            jobs[#jobs + 1] = j
            Net.Changed(KIND)
            ns.BoardAsk(KIND, "offer", { text = cmd == "R" and ("%s wants a ride here for %s."):format(who, Net.Money(j.price)) or ("%s offers to help click the portal."):format(who),
                yes = "Invite", no = "No", onYes = function() if Job(who) == j then Yes(j) end end, onNo = function() if Job(who) == j then No(j) end end })
        elseif cmd == "C" then
            if Job(who) then ns.P(who .. " doesn't need the ride anymore.") Drop(who) end
        elseif cmd == "L" then
            local j = Job(who)
            if j then j.st = "here" Say(("%s landed%s."):format(who, j.price > 0 and " and owes you " .. Net.Money(j.price) or "")) UpdateBar() end
        elseif ride and Net.Same(ride.who, who) then
            if cmd == "Y" and ride.st == "ask" then
                ride.st = "yes"
                Say(("%s said yes! Accept the group invite."):format(who))
            elseif cmd == "N" and ride.st ~= "here" then Say(("%s %s."):format(who, WHY[f[5]] or WHY.no)) EndRide()
            elseif cmd == "S" and ride.st ~= "here" then
                ride.st = "cast"
                Say(("%s is summoning you now. Stay out of fights and accept the summon when it pops up."):format(who))
            elseif cmd == "D" then ride = nil Net.Changed(KIND) end
        end
    end,
    gone = function(name)
        if ride and Net.Same(ride.who, name) and ride.st == "ask" then ns.P(ride.who .. " just logged off.") EndRide() end
        local j = Job(name)
        if j and j.st == "new" then Drop(name) end
    end,
})

---------------------------------------------------------------------------
-- the board
---------------------------------------------------------------------------
local find = ""
local function Match(e, words)
    local hay = (Net.Place(e) .. " " .. e.who):lower()
    for w in words:lower():gmatch("%S+") do if not hay:find(w, 1, true) then return false end end
    return true
end
local ST = { new = "wants a ride", yes = "invited", sent = "summoned, waiting for them", here = "landed" }
ns.BoardAdd({
    key = KIND, module = "summons", name = "Summons", order = 2, icon = ICON,
    modes = { { "find", "Get a ride" }, { "offer", "Give rides" } },
    can = { offer = Knows },
    bell = { label = "Summon", test = function() local want = find return function(e) return Match(e, want) end end },
    build = {
        find = function(p)
            p.box = UI.Edit(p, 2, -2, 170, "Where to?", nil, "Type a zone or town. \"Tell me when...\" uses the same words.")
            p.box:SetScript("OnTextChanged", function(self, user) if user then find = self:GetText() or "" ns.BoardRefresh(KIND) end end)
            p.st = UI.Text(p, 2, -30, 330)
            p.x = UI.Btn(p, 80, 20, "Cancel", function() if ride and ride.st == "here" then EndRide() else CancelRide() end ns.BoardRefresh() end)
            p.x:SetPoint("TOPRIGHT", 0, -26)
            p.leave = UI.Btn(p, 90, 20, "Leave group", function()
                if C_PartyInfo and C_PartyInfo.LeaveParty then pcall(C_PartyInfo.LeaveParty) elseif LeaveParty then LeaveParty() end
                EndRide()
            end)
            p.leave:SetPoint("RIGHT", p.x, "LEFT", -5, 0)
            return 50
        end,
        offer = function(p)
            p.go = UI.Btn(p, 150, 24, "", function() Open(not Net.IsOpen(KIND)) ns.BoardRefresh() end,
                "While you're open, everyone with UglyUI can see where you are, your price, and ask for a ride. You can walk around: the place follows you.")
            p.go:SetPoint("TOPLEFT", 0, -2)
            p.price = UI.Price(p, 166, -4, "Price", "summons", "price", "What a ride costs: 2g, 50s, or free.", KIND)
            p.help = UI.Btn(p, 160, 24, "", function() needHelp = not needHelp Net.Dirty(KIND) ns.BoardRefresh() end,
                "The ritual needs you and two more people. With this on, your row says you're looking for helpers and people nearby can offer.")
            p.help:SetPoint("TOPRIGHT", 0, -2)
            p.st = UI.Text(p, 2, -32, 500)
            return 50
        end,
    },
    update = {
        find = function(p)
            local r = ride
            p.st:SetText(not r and "|cff999999You pay when you land, by trading the gold yourself.|r"
                or r.st == "ask" and ("Asked |cffffd200%s|r. Waiting for an answer..."):format(r.who)
                or r.st == "yes" and ("|cff66ff66%s said yes.|r Accept the invite and wait for the summon."):format(r.who)
                or r.st == "cast" and ("|cff66ff66%s is summoning you now.|r"):format(r.who)
                or ("You landed. %s"):format(r.price > 0 and "Pay " .. r.who .. " " .. Net.Money(r.price) .. "." or "This one was free."))
            p.x:SetShown(r ~= nil)
            p.x.t:SetText(r and r.st == "here" and "Done" or "Cancel")
            p.leave:SetShown(r ~= nil and r.st == "here" and IsInGroup and ns.Truthy(IsInGroup()) or false)
        end,
        offer = function(p)
            local on, busy = Net.IsOpen(KIND)
            p.go.t:SetText(on and "Close up" or "Open for rides")
            p.go:Lit(on)
            if not p.price:HasFocus() then p.price:SetText(Net.MoneyText(S().price or 0)) end
            p.help.t:SetText(needHelp and "Asking for helpers" or "Need helpers?")
            p.help:Lit(needHelp)
            local n = Shards()
            p.st:SetText(("%s  -  %s soul shard%s  -  %d of 2 helpers with you"):format(
                on and (busy and "|cffff9933Paused|r" or "|cff66ff66Open|r") or "Closed", n == 0 and "|cffff5555no|r" or n, n == 1 and "" or "s", math.min(2, Helpers())))
        end,
    },
    rows = {
        find = function()
            local out, list = {}, {}
            for _, e in ipairs(Net.List(KIND)) do if Match(e, find) then list[#list + 1] = e end end
            table.sort(list, function(a, b)
                if a.state ~= b.state then return a.state > b.state end
                local pa, pb = Net.Place(a), Net.Place(b)
                if pa ~= pb then return pa < pb end
                local ca, cb = tonumber(a.f[1]) or 0, tonumber(b.f[1]) or 0
                if ca ~= cb then return ca < cb end
                return a.who < b.who
            end)
            for _, e in ipairs(list) do
                local d, secs = Net.Yards(e), nil
                local near = d and d < 250
                if not near then secs = Net.Travel(e) end
                local help = e.f[2] == "1"
                local info = UI.Who(e)
                if e.state == "b" then info = info .. "  -  busy right now"
                elseif near then info = info .. "  -  |cff66ff66right near you|r"
                elseif secs and secs > 90 then info = info .. ("  -  about %d min if you go yourself"):format(math.floor(secs / 60 + 0.5)) end
                if help then info = info .. "  -  |cffffb347needs helpers|r" end
                local mine = ride and Net.Same(ride.who, e.who)
                local kind = near and "H" or "R"
                out[#out + 1] = { icon = ICON, name = Net.Place(e), info = info, right = Net.Money(e.f[1]), dim = e.state == "b",
                    tip = { Net.Place(e), "Warlock: " .. e.who .. ", level " .. e.level, "Price: " .. Net.Money(e.f[1]), (tonumber(e.f[3]) or 0) > 0 and e.f[3] .. " in line already" or "Nobody in line" },
                    b1 = mine and { ride.st == "ask" and "Asked" or "Riding" } or e.state == "o" and { kind == "H" and "Help click" or "Ask", function() AskRide(e, kind) end } or nil,
                    b2 = { "Whisper", function() UI.Whisper(e.who) end } }
            end
            return out, find ~= "" and "No Warlock is open there right now.\n\nClick \"Tell me when...\" and you'll hear about it as soon as one is."
                or "No Warlocks are open right now.\n\nClick \"Tell me when...\" and you'll hear about it as soon as one is."
        end,
        offer = function()
            local out = {}
            for _, j in ipairs(jobs) do
                local unit = InGroup(j.who)
                local text = j.kind == "H" and (j.st == "new" and "offers to help click" or "helper") or ST[j.st]
                if j.kind == "R" and j.st == "yes" and unit then text = "in your group, ready to summon" end
                if j.st == "here" and j.price > 0 then text = "landed, owes you " .. Net.Money(j.price) end
                out[#out + 1] = { icon = j.kind == "H" and "Interface\\Icons\\INV_Misc_GroupNeedMore" or ICON, name = UI.Who(j), info = text .. "  -  " .. UI.Ago(j.t), right = j.kind == "R" and Net.Money(j.price) or "",
                    b1 = j.st == "new" and { "Invite", function() Yes(j) end } or { "Done", function() Done(j) end },
                    b2 = j.st == "new" and { "No", function() No(j) end } or { "Whisper", function() UI.Whisper(j.who) end } }
            end
            return out, Net.IsOpen(KIND) and "Nobody's asked yet. You can close this window: you'll get a popup when someone does."
                or "Set a price and open up. People see where you're standing, so stand where they want to go: dungeon doors and far-off towns do best."
        end,
    },
    foot = { find = "A summon takes the Warlock and two helpers, so it can be a short wait.",
             offer = "Take the gold in the trade window yourself. |cffffd200/usummon open|r and |cffffd200/usummon close|r work too." },
})

---------------------------------------------------------------------------
-- keeping up
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED" }) do pcall(ev.RegisterEvent, ev, e) end
ns.RegUnit(ev, "UNIT_SPELLCAST_START", "player")
ev:SetScript("OnEvent", function(_, e, unit, _, spell)
    if e == "UNIT_SPELLCAST_START" then
        if ns.Known(spell) == RITUAL and barFor and Net.IsOpen(KIND) then
            local u = InGroup(barFor.who)
            if u and ns.Truthy(UnitIsUnit("target", u)) then
                if barFor.st ~= "sent" then barFor.st = "sent" Net.Tell(barFor.sender, KIND, "S") end
                Net.Changed(KIND)
                C_Timer.After(1, UpdateBar)
            end
        end
    elseif next(jobs) or Bar then UpdateBar() end
end)
C_Timer.NewTicker(3, function()
    local now = GetTime()
    if ride then
        if ride.st == "ask" and now - ride.t > WAIT then
            ns.P(ride.who .. " didn't answer.")
            CancelRide()
        elseif ride and (ride.st == "yes" or ride.st == "cast") then
            if ride.kind == "R" and ride.far then local d = Net.Yards(ride.e) if d and d < 150 then Landed() end end
            if ride and now - ride.t > KEEP then EndRide() end
        end
    end
    for i = #jobs, 1, -1 do
        local j = jobs[i]
        if j.st == "new" and now - j.t > WAIT + 10 then table.remove(jobs, i) Net.Changed(KIND)
        elseif now - j.t > KEEP then table.remove(jobs, i) Net.Changed(KIND) end
    end
    if Net.IsOpen(KIND) and #jobs > 0 then UpdateBar() end
end)

function M.apply()
    if S().enabled == false then if Net.IsOpen(KIND) then Open(false) end return end
    UpdateBar()
end

SLASH_UGLYUISUMMON1, SLASH_UGLYUISUMMON2 = "/usummon", "/uride"
SlashCmdList.UGLYUISUMMON = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "open" then Open(true) elseif msg == "close" then Open(false)
    else ns.ShowBoard(KIND) end
end
