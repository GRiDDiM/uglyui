-- UglyUI - viewport edge lighting + themed edge art
-- A subtle glow / neon line around the screen, plus static art on the edges and corners:
-- lightning bolts, vines, flames, icicles, smoke or light rays depending on the theme.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "viewport",
    defaults = {
        enabled   = false,
        style     = "both",      -- "glow", "line", "both"
        color     = "border",
        glowSize  = 60,
        lineSize  = 2,
        alpha     = 0.35,
        pulse     = true,
        crackle   = false,       -- occasional flickers / flashes
        combatTint = true,
        lowHealth = true,
        art       = "lightning", -- edge art: none, lightning, nature, fire, ice, shadow, light
        bolts     = true,        -- art along the edges
        corners   = true,        -- art in the corners
        boltCount = 2,           -- lightning bolts per edge (other art covers the whole edge)
        boltSize  = 1,
        boltAlpha = 0.7,
        liveTicker = true,       -- Wall Street art: real auction prices on the top tape instead of the made-up ones
    },
}
ns.RegisterModule(M)
-- art lookups (ns.ArtTexture etc.) and the color/art lists live in the core (Shared.lua)

local f = CreateFrame("Frame", "UglyUIViewport", UIParent)
f:SetAllPoints(UIParent)
f:SetFrameStrata("BACKGROUND")
f:SetFrameLevel(0)
f:EnableMouse(false)
f:Hide()

local EDGE_H, EDGE_V = ns.MEDIA .. "EdgeH.tga", ns.MEDIA .. "EdgeV.tga"
local glows, lines = {}, {}

local function Glow(point1, point2, tex, coords)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(tex)
    t:SetTexCoord(unpack(coords))
    t:SetBlendMode("ADD")
    t:SetPoint(point1)
    t:SetPoint(point2)
    glows[#glows + 1] = t
    return t
end
local top    = Glow("TOPLEFT", "TOPRIGHT", EDGE_H, { 0, 1, 0, 1 })
local bottom = Glow("BOTTOMLEFT", "BOTTOMRIGHT", EDGE_H, { 0, 1, 1, 0 })
local left   = Glow("TOPLEFT", "BOTTOMLEFT", EDGE_V, { 0, 1, 0, 1 })
local right  = Glow("TOPRIGHT", "BOTTOMRIGHT", EDGE_V, { 1, 0, 0, 1 })

local function Line(p1, p2)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 1)
    t:SetBlendMode("ADD")
    t:SetPoint(p1)
    t:SetPoint(p2)
    lines[#lines + 1] = t
    return t
end
local lTop, lBottom = Line("TOPLEFT", "TOPRIGHT"), Line("BOTTOMLEFT", "BOTTOMRIGHT")
local lLeft, lRight = Line("TOPLEFT", "BOTTOMLEFT"), Line("TOPRIGHT", "BOTTOMRIGHT")

-- lightning: separate bolts at spots along each edge
local bolts = {}
local BOLT_SPOTS = { 0.24, 0.71, 0.47, 0.9 }
for edge = 1, 4 do                      -- 1 top, 2 bottom, 3 left, 4 right
    for k = 1, 4 do
        local b = f:CreateTexture(nil, "ARTWORK", nil, 1)
        b.edge, b.k = edge, k
        bolts[#bolts + 1] = b
    end
end
-- other art: one strip covering each whole edge (tiled)
local strips = {}
for edge = 1, 4 do
    local s = f:CreateTexture(nil, "ARTWORK", nil, 1)
    s.edge = edge
    strips[edge] = s
end
local corners = {}
local CORNER_DEF = { { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 },
                     { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 } }
for i, c in ipairs(CORNER_DEF) do
    local t = f:CreateTexture(nil, "ARTWORK", nil, 2)
    t:SetTexCoord(c[2], c[3], c[4], c[5])
    t:SetPoint(c[1])
    corners[i] = t
end

local t, nextCrackle, crackleT = 0, 3, 0
local flashTex
f:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    local V = db.viewport
    t = t + dt
    local r, g, b = ns.ColorRGB(V.color)
    local a = V.alpha

    if V.combatTint and UnitAffectingCombat("player") then
        r, g, b = r * 0.4 + 0.6, g * 0.4 + 0.1, b * 0.4 + 0.05
    end
    if V.pulse then a = a * (0.75 + 0.25 * math.sin(t * 1.6)) end

    local ok, low = pcall(function()
        local hp, hpMax = UnitHealth("player"), UnitHealthMax("player")
        return hpMax > 0 and hp / hpMax < 0.35
    end)
    if V.lowHealth and ok and low and not UnitIsDeadOrGhost("player") then
        r, g, b = 1, 0.12, 0.1
        a = math.max(a, 0.25) * (0.6 + 0.6 * math.abs(math.sin(t * 4)))
    end

    local lineA = a * 1.6
    if V.crackle then
        if t > nextCrackle then
            crackleT, nextCrackle = 0.18, t + 2 + math.random() * 5
            local pool = {}
            for _, list in ipairs({ bolts, strips, corners }) do
                for _, x in ipairs(list) do if x:IsShown() then pool[#pool + 1] = x end end
            end
            flashTex = pool[math.random(math.max(1, #pool))]
        end
        if crackleT > 0 then
            crackleT = crackleT - dt
            lineA = lineA * (1.5 + math.random() * 2.5)
        end
    end

    for _, tex in ipairs(glows) do tex:SetVertexColor(r, g, b, math.min(1, a)) end
    for _, tex in ipairs(lines) do tex:SetVertexColor(r, g, b, math.min(1, lineA)) end

    local artA = V.boltAlpha * (V.pulse and (0.8 + 0.2 * math.sin(t * 1.6)) or 1)
    local art = ns.HolidayArt and ns.HolidayArt() or V.art
    local shadow = art == "shadow"
    local ar, ag, ab = math.min(1, r + 0.25), math.min(1, g + 0.25), math.min(1, b + 0.25)
    if shadow then ar, ag, ab = r * 0.35, g * 0.25, b * 0.4 end   -- smoke darkens instead of glowing
    if ns.ArtBaked(art) then ar, ag, ab = 1, 1, 1 end
    for _, list in ipairs({ bolts, strips, corners }) do
        for _, tex in ipairs(list) do
            local a2 = artA
            if crackleT > 0 and tex == flashTex then a2 = 1 end
            tex:SetVertexColor(ar, ag, ab, a2)
        end
    end
end)


---------------------------------------------------------------------------
-- Live price tape (Wall Street art): the art's top strip has made-up quotes baked in, so a dark band
-- covers them and real ones scroll across: price changes between your auction scans, and your gold.
---------------------------------------------------------------------------
local tape = CreateFrame("Frame", "UglyUIPriceTape", f)
tape:SetPoint("TOPLEFT") tape:SetPoint("TOPRIGHT")   -- tape on top, candlesticks along the bottom
tape:SetFrameLevel(f:GetFrameLevel() + 5)
tape:Hide()
tape.bg = tape:CreateTexture(nil, "ARTWORK")
tape.bg:SetAllPoints()
tape.bg:SetColorTexture(6 / 255, 14 / 255, 10 / 255, 0.97)
tape.clip = CreateFrame("Frame", nil, tape)
tape.clip:SetAllPoints()
tape.clip:SetClipsChildren(true)
tape.text = { tape.clip:CreateFontString(nil, "OVERLAY"), tape.clip:CreateFontString(nil, "OVERLAY") }
local tapeX, tapeW, goldStart = 0, 1, nil
local UP = "|T" .. ns.MEDIA .. "ArrowUp.tga:0:0:0:0:64:64:0:64:0:64:60:230:110|t"
local DN = "|T" .. ns.MEDIA .. "ArrowDown.tga:0:0:0:0:64:64:0:64:0:64:255:70:70|t"

local function TapeText()
    local parts = {}
    local money = GetMoney and GetMoney() or 0
    goldStart = goldStart or money
    local dg = money - goldStart
    local gold = (ns.TreasurerMoney and ns.TreasurerMoney(money)) or tostring(math.floor(money / 10000)) .. "g"
    parts[#parts + 1] = ("|cffe1e6e1GOLD|r %s %s"):format(gold,
        dg == 0 and "|cff888888(session)|r" or ((dg > 0 and ("|cff3ce66e" .. UP .. "+") or ("|cffff4646" .. DN .. "-"))
            .. ((ns.TreasurerMoney and ns.TreasurerMoney(math.abs(dg))) or "") .. "|r"))
    local rows = ns.TreasurerTicker and ns.TreasurerTicker(24) or {}
    for _, r in ipairs(rows) do
        local up = r.pct >= 0
        parts[#parts + 1] = ("|cffe1e6e1%s|r %s %s%s%.1f%%|r"):format(r.sym, ns.TreasurerMoney and ns.TreasurerMoney(r.price) or "",
            up and "|cff3ce66e" or "|cffff4646", up and (UP .. "+") or (DN .. ""), r.pct)
    end
    if #rows == 0 then
        parts[#parts + 1] = "|cffe6b946Scan your bags at the auction house twice (an hour or more apart) to see price moves here|r"
    end
    return table.concat(parts, "      |cff3a5a46|||r      ") .. "      |cff3a5a46|||r      "
end

local function TapeRefresh()
    local V = db and db.viewport
    local on = V and V.enabled and V.bolts and V.art == "market" and V.liveTicker and not (ns.HolidayArt and ns.HolidayArt())
    tape:SetShown(on and true or false)
    if not on then return end
    local sz = V.boltSize or 1
    tape:SetHeight(math.floor(23 * sz + 0.5))
    local fontSize = math.max(9, math.floor(13 * sz + 0.5))
    local str = TapeText()
    for _, t in ipairs(tape.text) do
        t:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fontSize, "OUTLINE")
        t:SetText(str)
        t:SetAlpha(math.min(1, (V.boltAlpha or 0.7) + 0.3))
    end
    tapeW = math.max(200, tape.text[1]:GetStringWidth())
end
ns.PriceTapeRefresh = TapeRefresh

local tapeAcc = 0
tape:SetScript("OnUpdate", function(self, dt)
    tapeX = tapeX - dt * 40
    if tapeX <= -tapeW then tapeX = tapeX + tapeW end
    local h = self:GetHeight()
    self.text[1]:ClearAllPoints() self.text[1]:SetPoint("LEFT", self.clip, "LEFT", tapeX, 0)
    self.text[2]:ClearAllPoints() self.text[2]:SetPoint("LEFT", self.clip, "LEFT", tapeX + tapeW, 0)
    tapeAcc = tapeAcc + dt
    if tapeAcc > 30 then tapeAcc = 0 TapeRefresh() end   -- picks up new scans and gold
end)
local tapeEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_MONEY", "AUCTION_HOUSE_CLOSED" }) do pcall(tapeEv.RegisterEvent, tapeEv, e) end
tapeEv:SetScript("OnEvent", function() if tape:IsShown() then TapeRefresh() end end)

function M.apply()
    db = ns.GetDB()
    local V = db.viewport
    f:SetShown(V.enabled)
    if not V.enabled then return end
    local showGlow = V.style ~= "line"
    local showLine = V.style ~= "glow"
    top:SetHeight(V.glowSize) bottom:SetHeight(V.glowSize)
    left:SetWidth(V.glowSize) right:SetWidth(V.glowSize)
    lTop:SetHeight(V.lineSize) lBottom:SetHeight(V.lineSize)
    lLeft:SetWidth(V.lineSize) lRight:SetWidth(V.lineSize)
    for _, tex in ipairs(glows) do tex:SetShown(showGlow) end
    for _, tex in ipairs(lines) do tex:SetShown(showLine) end

    local holiday = ns.HolidayArt and ns.HolidayArt()   -- holiday decorations over any theme (UglyUI/Holiday.lua)
    local art = holiday or V.art or "lightning"
    local hasArt = art ~= "none"
    local blend = ns.ArtBlend(art)
    local sz = V.boltSize
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()

    for _, b in ipairs(bolts) do
        local show = hasArt and V.bolts and art == "lightning" and b.k <= V.boltCount
        b:SetShown(show)
        if show then
            local v = (b.edge * 2 + b.k) % 3 + 1
            b:SetTexture(ns.ArtTexture("lightning", v, b.edge > 2))
            b:SetBlendMode("ADD")
            if b.edge == 2 then b:SetTexCoord(0, 1, 1, 0) elseif b.edge == 4 then b:SetTexCoord(1, 0, 0, 1)
            else b:SetTexCoord(0, 1, 0, 1) end
            local frac = BOLT_SPOTS[b.k]
            b:ClearAllPoints()
            if b.edge <= 2 then
                b:SetSize(340 * sz, 42 * sz)
                b:SetPoint(b.edge == 1 and "TOP" or "BOTTOM", f, b.edge == 1 and "TOP" or "BOTTOM",
                    (frac - 0.5) * W, b.edge == 1 and (8 * sz) or (-8 * sz))
            else
                b:SetSize(42 * sz, 340 * sz)
                b:SetPoint(b.edge == 3 and "LEFT" or "RIGHT", f, b.edge == 3 and "LEFT" or "RIGHT",
                    b.edge == 3 and (-8 * sz) or (8 * sz), (0.5 - frac) * H)
            end
        end
    end

    for edge, s in ipairs(strips) do
        local show = hasArt and (V.bolts or holiday) and art ~= "lightning"
        s:SetShown(show)
        if show then
            local vertical = edge > 2
            s:SetTexture(ns.ArtTexture(art, edge, vertical), vertical and "CLAMP" or "REPEAT", vertical and "REPEAT" or "CLAMP")
            s:SetBlendMode(blend)
            local thick = 64 * sz
            local reps = (vertical and H or W) / (512 * sz)
            s:ClearAllPoints()
            if edge == 1 then
                s:SetPoint("TOPLEFT") s:SetPoint("TOPRIGHT") s:SetHeight(thick)
                s:SetTexCoord(0, reps, 0, 1)
            elseif edge == 2 then
                s:SetPoint("BOTTOMLEFT") s:SetPoint("BOTTOMRIGHT") s:SetHeight(thick)
                s:SetTexCoord(0, reps, 1, 0)
            elseif edge == 3 then
                s:SetPoint("TOPLEFT") s:SetPoint("BOTTOMLEFT") s:SetWidth(thick)
                s:SetTexCoord(0, 1, 0, reps)
            else
                s:SetPoint("TOPRIGHT") s:SetPoint("BOTTOMRIGHT") s:SetWidth(thick)
                s:SetTexCoord(1, 0, 0, reps)
            end
        end
    end

    for i, c in ipairs(corners) do
        c:SetShown(hasArt and (V.corners or holiday) and true or false)
        if hasArt then
            c:SetTexture(ns.ArtCorner(art))
            c:SetBlendMode(blend)
            local d = CORNER_DEF[i]
            c:SetTexCoord(d[2], d[3], d[4], d[5])
        end
        c:SetSize(220 * sz, 220 * sz)
    end
    TapeRefresh()
end
