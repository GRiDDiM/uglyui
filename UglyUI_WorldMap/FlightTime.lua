-- UglyUI - flight times: how long each flight takes, on the flight master's map, and a landing countdown while you fly.
-- Every flight you take is timed and remembered (all your characters), so the numbers get exact. Until then:
-- times players have measured in Forever, else an estimate from the distance, marked with a ~.

local ns = UglyUI
if not ns then return end
local FT = {}
ns.FlightTime = FT
local db
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SPEED, DETOUR = 30, 1.3   -- yards a second; flights wind about 30% further than a straight line

-- seconds, measured by players in WoW Forever (Dec 2026)
local SEED = {
    ["stormwind>ironforge"] = 259, ["ironforge>stormwind"] = 210, ["stormwind>lakeshire"] = 113, ["stormwind>darkshire"] = 116,
    ["darkshire>stormwind"] = 88, ["stormwind>sentinel hill"] = 78, ["sentinel hill>stormwind"] = 82, ["stormwind>booty bay"] = 244,
    ["stormwind>morgan's vigil"] = 157, ["stormwind>nethergarde keep"] = 176, ["sentinel hill>darkshire"] = 97,
    ["sentinel hill>lakeshire"] = 130, ["lakeshire>darkshire"] = 61, ["lakeshire>farholde keep"] = 132,
    ["menethil harbor>ironforge"] = 89, ["ironforge>menethil harbor"] = 130, ["ironforge>thelsamar"] = 102,
    ["ironforge>refuge pointe"] = 253, ["ironforge>southshore"] = 266, ["menethil harbor>refuge pointe"] = 113,
    ["refuge pointe>southshore"] = 87, ["southshore>menethil harbor"] = 110, ["aerie peak>southshore"] = 87,
    ["aerie peak>menethil harbor"] = 126, ["hammerfall>undercity"] = 259, ["the sepulcher>undercity"] = 112, ["orgrimmar>crossroads"] = 110,
}

local function N(v) v = ns.Known(v) return type(v) == "number" and v or nil end
local function W() return db and db.worldmap end
local function On() return W() and W().flightTimes ~= false end
local function Short(name) return (tostring(name):gsub(",.*$", "")) end
local function Key(a, b) return Short(a):lower() .. ">" .. Short(b):lower() end
local function Clock(s) s = math.max(0, math.floor(s + 0.5)) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
FT.Clock = Clock
local function Flying() return UnitOnTaxi and ns.Truthy(UnitOnTaxi("player")) or false end

---------------------------------------------------------------------------
-- How long is a flight?
---------------------------------------------------------------------------
-- where every flight master is, in yards: read from the open flight map
local spots = {}
local function ReadSpots()
    local map = GetTaxiMapID and N(GetTaxiMapID()) or nil
    if not (map and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
    for _, n in ipairs(ok and type(list) == "table" and list or {}) do
        if n.name and n.position then
            local x, y
            if n.position.GetXY then x, y = n.position:GetXY() else x, y = n.position.x, n.position.y end
            x, y = N(x), N(y)
            if x and y then
                local ok2, c, w = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
                local wx, wy = ok2 and w and N(w.x), ok2 and w and N(w.y)
                if wx and wy then spots[Short(n.name):lower()] = { c, wx, wy } end
            end
        end
    end
end
-- one hop: seconds, measured?
local function Leg(a, b)
    local k = Key(a, b)
    local own = W().flightLog and W().flightLog[k]
    if own then return own, true end
    if SEED[k] then return SEED[k], true end
    local p, q = spots[Short(a):lower()], spots[Short(b):lower()]
    if not (p and q and p[1] == q[1]) then return nil end
    return math.sqrt((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) / SPEED * (W().flightDetour or DETOUR), false
end
-- the stops on the way to a flight map slot: { "Stormwind, Elwynn", ..., destination }
local function Stops(slot, from, to)
    local out = { from }
    local n = GetNumRoutes and N(GetNumRoutes(slot)) or 0
    for i = 1, n do
        local ok, s = pcall(function() return TaxiGetNodeSlot(slot, i, false) end)
        local name = ok and N(s) and ns.Known(TaxiNodeName(s))
        if not name or name == "" or name == "INVALID" then return { from, to } end
        out[#out + 1] = name
    end
    if out[#out] ~= to then return { from, to } end
    return out
end
-- a whole trip: seconds, measured?, stops
function FT.Trip(slot)
    local to = ns.Known(TaxiNodeName(slot))
    local from
    for i = 1, NumTaxiNodes() do if TaxiNodeGetType(i) == "CURRENT" then from = ns.Known(TaxiNodeName(i)) end end
    if not (from and to) then return end
    local own = W().flightLog and W().flightLog[Key(from, to)]
    local stops = Stops(slot, from, to)
    if own then return own, true, stops, from, to end
    local sum, sure = 0, true
    for i = 2, #stops do
        local t, m = Leg(stops[i - 1], stops[i])
        if not t then return nil, false, stops, from, to end
        sum, sure = sum + t, sure and m
    end
    return sum, sure, stops, from, to
end
local function Say(t, sure) return (sure and "" or "~") .. Clock(t) end

---------------------------------------------------------------------------
-- On the flight master's map
---------------------------------------------------------------------------
local labels = {}
local function LabelOn(pin, slot)
    local l = labels[pin]
    if not l then
        l = CreateFrame("Frame", nil, pin)
        l:SetSize(46, 14)
        l:SetPoint("TOP", pin, "BOTTOM", 0, 1)
        l:SetFrameLevel((pin:GetFrameLevel() or 1) + 2)
        l.bg = l:CreateTexture(nil, "BACKGROUND")
        l.bg:SetColorTexture(0, 0, 0, 0.6)
        l.t = l:CreateFontString(nil, "OVERLAY")
        l.t:SetFont(font, 11, "OUTLINE")
        l.t:SetPoint("CENTER")
        l.bg:SetPoint("TOPLEFT", l.t, "TOPLEFT", -2, 1)
        l.bg:SetPoint("BOTTOMRIGHT", l.t, "BOTTOMRIGHT", 2, -1)
        labels[pin] = l
    end
    local kind = On() and slot and TaxiNodeGetType(slot)
    local t, sure
    if kind == "REACHABLE" then t, sure = FT.Trip(slot) end
    l:SetShown(t ~= nil)
    if t then
        l.t:SetText(Say(t, sure))
        if sure then l.t:SetTextColor(1, 1, 1) else l.t:SetTextColor(1, 0.86, 0.45) end
    end
end
-- under the game's own tooltip for a flight master
local function Tip(slot)
    if not (On() and slot and GameTooltip:IsShown()) or TaxiNodeGetType(slot) ~= "REACHABLE" then return end
    local t, sure, stops = FT.Trip(slot)
    if not t then return end
    GameTooltip:AddDoubleLine("Flight time", (sure and "" or "about ") .. Clock(t), 0.2, 0.8, 1, 1, 1, 1)
    if date then GameTooltip:AddDoubleLine("You'd land at", date("%H:%M", time() + t), 0.2, 0.8, 1, 1, 1, 1) end
    if stops and #stops > 2 then
        local via = {}
        for i = 2, #stops - 1 do via[#via + 1] = Short(stops[i]) end
        GameTooltip:AddLine("Over " .. table.concat(via, ", "), 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end
local hooked = {}
local function Slot(pin) return pin.taxiNodeData and N(pin.taxiNodeData.slotIndex) or nil end
local function Draw()
    if not (On() and NumTaxiNodes and TaxiNodeName and TaxiNodeGetType) or (N(NumTaxiNodes()) or 0) == 0 then
        for _, l in pairs(labels) do l:Hide() end
        return
    end
    local FM = _G.FlightMapFrame
    if FM and FM:IsShown() and FM.EnumerateAllPins then
        for pin in FM:EnumerateAllPins() do
            if pin.taxiNodeData then
                LabelOn(pin, Slot(pin))
                if not hooked[pin] and type(pin.OnMouseEnter) == "function" then
                    hooked[pin] = true
                    hooksecurefunc(pin, "OnMouseEnter", function(p) ns.Guard("Flight times", Tip, Slot(p)) end)
                end
            end
        end
    end
    if _G.TaxiFrame and TaxiFrame:IsShown() then
        for i = 1, NumTaxiNodes() do
            local b = _G["TaxiButton" .. i]
            if b then
                LabelOn(b, i)
                if not hooked[b] then
                    hooked[b] = true
                    b:HookScript("OnEnter", function(self) ns.Guard("Flight times", Tip, self:GetID()) end)
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- In the air: where you're going and when you land
---------------------------------------------------------------------------
local bar = CreateFrame("Frame", "UglyUIFlightBar", UIParent)
bar:SetSize(280, 22)
bar:SetFrameStrata("MEDIUM")
bar:SetMovable(true)
bar:SetClampedToScreen(true)
bar:Hide()
bar.edge = bar:CreateTexture(nil, "BACKGROUND")
bar.edge:SetPoint("TOPLEFT", -1, 1)
bar.edge:SetPoint("BOTTOMRIGHT", 1, -1)
bar.back = bar:CreateTexture(nil, "BORDER")
bar.back:SetAllPoints()
bar.back:SetColorTexture(0.04, 0.04, 0.06, 0.9)
bar.fill = bar:CreateTexture(nil, "ARTWORK")
bar.fill:SetPoint("TOPLEFT")
bar.fill:SetPoint("BOTTOMLEFT")
bar.l, bar.r, bar.s = bar:CreateFontString(nil, "OVERLAY"), bar:CreateFontString(nil, "OVERLAY"), bar:CreateFontString(nil, "OVERLAY")
bar.l:SetFont(font, 12, "OUTLINE")
bar.r:SetFont(font, 13, "OUTLINE")
bar.s:SetFont(font, 10, "OUTLINE")
bar.r:SetPoint("RIGHT", -6, 0)
bar.l:SetPoint("LEFT", 6, 0)
bar.l:SetPoint("RIGHT", bar.r, "LEFT", -6, 0)
bar.l:SetJustifyH("LEFT")
bar.l:SetWordWrap(false)
bar.s:SetPoint("TOP", bar, "BOTTOM", 0, -3)
bar.s:SetTextColor(0.8, 0.8, 0.85)
ns.CreateMover(bar, "Flight time", function(p) W().flightPoint = p end)

-- the flight you're on: { from, to, t = when it took off (clock time), eta = seconds, sure }. Kept over a /reload.
local function Cur() local c = _G.UglyUICharDB return c and c.flight or nil end
local function SetCur(f) if _G.UglyUICharDB then UglyUICharDB.flight = f end end
local picked
-- seconds left, name of the place; nil when you're not flying or nobody knows
function ns.FlightLeft()
    local f = Cur()
    if not (f and f.t and f.eta and Flying()) then return nil end
    return math.max(0, f.eta - (time() - f.t)), Short(f.to), f.sure
end
local function Paint()
    local f = Cur()
    if not (On() and f and f.t and Flying()) then bar:Hide() return end
    local gone = time() - f.t
    local r, g, b = 0.35, 0.75, 1
    bar.edge:SetColorTexture(r * 0.6, g * 0.6, b * 0.6, 1)
    bar.l:SetText(Short(f.to))
    if f.eta then
        local left = f.eta - gone
        bar.fill:SetWidth(math.max(0.01, bar:GetWidth() * math.min(1, gone / f.eta)))
        bar.fill:SetColorTexture(r, g, b, 0.55)
        bar.r:SetText(left > 0 and Say(left, f.sure) or "any moment")
        bar.s:SetText(left > 0 and date and ("landing at " .. date("%H:%M", time() + left)) or "")
    else   -- no idea yet: count up, next time it's known
        bar.fill:SetWidth(0.01)
        bar.r:SetText(Clock(gone))
        bar.s:SetText(f.early and "landing at the next stop" or "first time on this route: timing it for you")
    end
    bar:Show()
end
local function Took(f, secs)
    local w = W()
    w.flightLog = type(w.flightLog) == "table" and w.flightLog or {}
    w.flightLog[Key(f.from, f.to)] = math.floor(secs + 0.5)
    -- how far off the plain distance was: makes the next guesses better
    if f.guess and f.guess > 20 then
        local d = (w.flightDetour or DETOUR) * secs / f.guess
        w.flightDetour = math.max(1, math.min(1.9, (w.flightDetour or DETOUR) * 0.85 + d * 0.15))
    end
end
local function Land()
    local f = Cur()
    SetCur(nil)
    bar:Hide()
    if not (f and f.t) or f.early then return end
    local secs = time() - f.t
    -- cut short (logged out, summoned away): way off what it should be, so don't learn from it
    if secs < 10 or secs > 1200 or f.eta and (secs < f.eta * (f.sure and 0.8 or 0.45) or secs > f.eta * (f.sure and 1.3 or 2.5)) then return end
    Took(f, secs)
end

if hooksecurefunc and TakeTaxiNode then
    hooksecurefunc("TakeTaxiNode", function(slot)
        if not (db and W()) then return end
        local ok, t, sure, _, from, to = pcall(FT.Trip, slot)
        -- by now the flight map may be closing: Draw looked every destination up while it was open
        local p = ok and to and { from = from, to = to, eta = t, sure = sure } or FT.cache and FT.cache[slot]
        if p then picked = { from = p.from, to = p.to, eta = p.eta, sure = p.sure, guess = not p.sure and p.eta or nil, at = GetTime() } end
    end)
end
if TaxiRequestEarlyLanding then
    hooksecurefunc("TaxiRequestEarlyLanding", function() local f = Cur() if f then f.early, f.eta = true, nil end end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TAXIMAP_OPENED", "TAXIMAP_CLOSED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local open, acc, slow = false, 0, 0
ev:SetScript("OnEvent", function(_, e, login)
    db = db or ns.GetDB()
    if not W() then return end
    if e == "TAXIMAP_OPENED" then
        open = true
        ns.Guard("Flight times", function()
            ReadSpots()
            FT.cache = {}
            for i = 1, NumTaxiNodes() do
                if TaxiNodeGetType(i) == "REACHABLE" then
                    local t, sure, _, from, to = FT.Trip(i)
                    if to then FT.cache[i] = { from = from, to = to, eta = t, sure = sure } end
                end
            end
        end)
        slow = 9   -- draw right away
    elseif e == "TAXIMAP_CLOSED" then open = false
    elseif e == "PLAYER_ENTERING_WORLD" and login == true then SetCur(nil)
    end
end)
ev:SetScript("OnUpdate", function(_, dt)
    acc, slow = acc + dt, slow + dt
    if open and slow > 0.25 then slow = 0 ns.Guard("Flight times", Draw) end
    if acc < 0.2 then return end
    acc = 0
    if not (db and W()) then return end
    local f = Cur()
    if picked and Flying() then   -- took off
        SetCur({ from = picked.from, to = picked.to, eta = picked.eta, sure = picked.sure, guess = picked.guess, t = time() })
        picked = nil
    elseif picked and GetTime() - picked.at > 8 then picked = nil end   -- no money, or you walked off
    if f and f.t and not Flying() and not picked then Land() return end
    if f then ns.Guard("Flight times", Paint) elseif bar:IsShown() then bar:Hide() end
end)

function FT.Apply()
    db = ns.GetDB()
    -- above the mission circle, or below the wide mission bar and the waypoint arrow
    local p = W().flightPoint or { "TOP", "TOP", 0, db.mission and db.mission.style == "circle" and -34 or -240 }
    bar:ClearAllPoints()
    bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    if not On() then bar:Hide() end
end
