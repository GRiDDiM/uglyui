-- UglyUI - Fanfare: arcade score & combos, JRPG battle summary, level-up toast,
-- crit fanfare, announcer voice (WoW's built-in text-to-speech) and an original chiptune sound pack.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "fun",
    defaults = {
        windowStyle = "ugly",                 -- "ugly" (stage-clear card in your theme), "theme" (plain), "jrpg" (classic blue)
        summary  = { enabled = true, secs = 10, minFight = 5, side = "right", showDefeat = true },
        levelup  = { enabled = true, secs = 30, hideGame = true },
        crit     = { banner = true, sound = true },
        score    = { enabled = true, hud = false, comboWindow = 4, point = { "TOP", "TOP", 0, -4 } },
        gameover = { enabled = true },
    },
}
ns.RegisterModule(M)
ns.WINDOW_STYLES = { "ugly", "theme", "jrpg" }
ns.SUMMARY_SIDES = { "right", "left" }

local function F() return db and db.fun end
local function Migrate()
    if db and db.fun and not db.fun.uglyCard then
        if db.fun.windowStyle == "jrpg" then db.fun.windowStyle = "ugly" end   -- the old default
        db.fun.uglyCard = true
    end
    if db and db.fun and db.fun.levelup and db.fun.levelup.secs == 12 then db.fun.levelup.secs = 30 end
end
local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
-- sounds, announcer voice and the big banner live in the core (Shared.lua)

---------------------------------------------------------------------------
-- JRPG-style windows (battle summary, level up)
---------------------------------------------------------------------------
local function Window(name, w)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, 100)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f.edge = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    f.edge:SetAllPoints()
    f.inner = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.inner:SetPoint("TOPLEFT", 3, -3)
    f.inner:SetPoint("BOTTOMRIGHT", -3, 3)
    f.shine = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    f.shine:SetPoint("TOPLEFT", 3, -3)
    f.shine:SetPoint("TOPRIGHT", -3, -3)
    f.shine:SetHeight(30)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(font, 26, "THICKOUTLINE")
    f.title:SetPoint("TOP", 0, -12)
    f.body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.body:SetPoint("TOPLEFT", 18, -50)
    f.body:SetPoint("RIGHT", -18, 0)
    f.body:SetJustifyH("LEFT")
    f.body:SetSpacing(4)
    f.done = CreateFrame("Button", nil, f)
    f.done:SetSize(80, 22)
    f.done:SetPoint("BOTTOMRIGHT", -12, 10)
    f.done.bg = f.done:CreateTexture(nil, "BACKGROUND")
    f.done.bg:SetAllPoints()
    f.done.text = f.done:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.done.text:SetPoint("CENTER")
    f.done.text:SetText("Done")
    local hl = f.done:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.2)
    f.done:SetScript("OnClick", function() f:Hide() end)

    -- "ugly" skin parts (shown only in that style)
    f.accent = f:CreateTexture(nil, "BORDER")
    f.accent:SetPoint("TOPLEFT", 3, -3)
    f.accent:SetPoint("BOTTOMLEFT", 3, 3)
    f.accent:SetWidth(4)
    f.glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.glow:SetTexture(ns.SOFT)
    f.glow:SetBlendMode("ADD")
    f.glow:SetSize(w * 0.8, 70)
    f.glow:SetPoint("TOPLEFT", -10, 6)
    f.artTop = f:CreateTexture(nil, "BORDER", nil, 1)
    f.artTop:SetPoint("TOPLEFT", 0, 8)
    f.artTop:SetPoint("TOPRIGHT", 0, 8)
    f.artTop:SetHeight(16)
    f.artBot = f:CreateTexture(nil, "BORDER", nil, 1)
    f.artBot:SetPoint("BOTTOMLEFT", 0, -8)
    f.artBot:SetPoint("BOTTOMRIGHT", 0, -8)
    f.artBot:SetHeight(16)
    f.sweep = f:CreateTexture(nil, "OVERLAY", nil, 2)
    f.sweep:SetTexture(ns.SOFT)
    f.sweep:SetBlendMode("ADD")
    f.sweep:SetSize(70, 60)
    f.sub = f:CreateFontString(nil, "OVERLAY")
    f.sub:SetFont(font, 11, "OUTLINE")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 2, -2)
    f.badge = CreateFrame("Frame", nil, f)
    f.badge:SetSize(54, 54)
    f.badge:SetPoint("TOPRIGHT", -12, -10)
    f.badge.ring = f.badge:CreateTexture(nil, "ARTWORK")
    f.badge.ring:SetAllPoints()
    f.badge.ring:SetTexture(ns.SHAPES.ring)
    f.badge.fill = f.badge:CreateTexture(nil, "BACKGROUND")
    f.badge.fill:SetPoint("TOPLEFT", 4, -4)
    f.badge.fill:SetPoint("BOTTOMRIGHT", -4, 4)
    f.badge.fill:SetTexture(ns.SHAPES.circle)
    f.badge.letter = f.badge:CreateFontString(nil, "OVERLAY")
    f.badge.letter:SetFont(font, 30, "THICKOUTLINE")
    f.badge.letter:SetPoint("CENTER", 1, 0)
    f.badge.cap = f.badge:CreateFontString(nil, "OVERLAY")
    f.badge.cap:SetFont(font, 8, "OUTLINE")
    f.badge.cap:SetPoint("TOP", f.badge, "BOTTOM", 0, -1)
    f.badge.cap:SetText("RANK")
    f.badge:Hide()
    f.tiles, f.rows, f.icons = {}, {}, {}

    f:SetScript("OnUpdate", function(self, dt)
        if self.ugly then
            self.anim = (self.anim or 0) + dt
            local a = self.anim
            -- shimmering edge art
            self.scroll = ((self.scroll or 0) + dt * 0.06) % 1
            local reps = self:GetWidth() / 128
            self.artTop:SetTexCoord(self.scroll, self.scroll + reps, 0, 1)
            self.artBot:SetTexCoord(-self.scroll, -self.scroll + reps, 1, 0)
            -- quick fade in, a light sweep across the title, the rank badge punching in, numbers counting up
            if a < 0.25 and not self:IsMouseOver() then self:SetAlpha(a / 0.25) end
            if a > 0.15 and a < 1.0 then
                self.sweep:Show()
                self.sweep:ClearAllPoints()
                self.sweep:SetPoint("CENTER", self, "TOPLEFT", -40 + (self:GetWidth() + 80) * ((a - 0.15) / 0.85), -30)
            else
                self.sweep:Hide()
            end
            if self.badge:IsShown() then
                local p = math.min(1, math.max(0, (a - 0.35) / 0.22))
                self.badge:SetScale(1 + (1 - p) * 0.8)
                self.badge:SetAlpha(p)
            end
            local c = math.min(1, math.max(0, (a - 0.2) / 0.9))
            c = 1 - (1 - c) * (1 - c)   -- ease out
            for _, t in ipairs(self.tiles) do
                if t:IsShown() and t.target then t.value:SetText(t.fmt(t.target * c)) end
            end
        end
        if self:IsMouseOver() then self.t = 0 self:SetAlpha(1) return end
        -- the countdown is frozen while you fight (at least 5s left for after), so you get to read it
        if self.holdCombat and (InCombatLockdown() or UnitAffectingCombat("player")) and (self.t or 0) < (self.life or 10) then
            self.t = math.min(self.t or 0, math.max(0, (self.life or 10) - 5))
            self:SetAlpha(1)
            return
        end
        self.t = (self.t or 0) + dt
        local life = self.life or 10
        if self.t > life then
            local a = 1 - (self.t - life)
            self:SetAlpha(math.max(0, a))
            if a <= 0 then self:Hide() end
        end
    end)
    f:Hide()
    return f
end

local function UglyParts(f, on)
    for _, k in ipairs({ "accent", "glow", "artTop", "artBot", "sub" }) do f[k]:SetShown(on) end
    if not on then
        f.badge:Hide() f.sweep:Hide()
        for _, t in ipairs(f.tiles) do t:Hide() end
        for _, r in ipairs(f.rows) do r:Hide() end
        for _, i in ipairs(f.icons) do i:Hide() end
    end
    f.ugly = on
end

local function StyleWindow(f)
    local style = F().windowStyle
    UglyParts(f, style == "ugly")
    f.title:ClearAllPoints()
    f.title:SetPoint("TOP", 0, -12)
    f.body:Show()
    f.done.text:SetText("Done")
    if style == "ugly" then
        local r, g, b = ns.BorderRGB()
        local art = (db.viewport and db.viewport.art) or "lightning"
        if art == "none" then art = "lightning" end
        f.edge:SetColorTexture(r, g, b, 0.35)
        if f.inner.SetGradient and CreateColor then
            f.inner:SetColorTexture(1, 1, 1, 1)
            f.inner:SetGradient("VERTICAL", CreateColor(0.01, 0.01, 0.02, 0.96), CreateColor(0.05, 0.05, 0.09, 0.93))
        else
            f.inner:SetColorTexture(0.03, 0.03, 0.05, 0.94)
        end
        f.shine:SetColorTexture(r, g, b, 0.06)
        f.accent:SetColorTexture(r, g, b, 1)
        for _, t in ipairs({ f.artTop, f.artBot }) do
            t:SetTexture(ns.ArtTexture(art, 1, false), "REPEAT", "CLAMP")
            t:SetBlendMode(ns.ArtBlend(art))
            if ns.ArtBaked(art) then t:SetVertexColor(1, 1, 1, 0.9) else t:SetVertexColor(r, g, b, 0.9) end
        end
        f.sweep:SetVertexColor(1, 1, 1, 0.35)
        f.done.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 1)
        f.done.text:SetText("OK")
        f.title:ClearAllPoints()
        f.title:SetPoint("TOPLEFT", 18, -16)
        f.sub:SetText("")
        f.anim, f.scroll = 0, 0
        return
    end
    if style == "jrpg" then
        f.edge:SetColorTexture(0.95, 0.95, 1, 1)
        f.inner:SetColorTexture(0.06, 0.1, 0.42, 0.94)
        f.shine:SetColorTexture(0.35, 0.45, 0.95, 0.35)
        f.done.bg:SetColorTexture(0.15, 0.25, 0.7, 1)
    else
        local r, g, b = ns.BorderRGB()
        f.edge:SetColorTexture(r, g, b, 0.95)
        f.inner:SetColorTexture(0.03, 0.03, 0.05, 0.94)
        f.shine:SetColorTexture(r, g, b, 0.15)
        f.done.bg:SetColorTexture(r * 0.4, g * 0.4, b * 0.4, 1)
    end
end

-- refresh = the window is already up (loot arrived after the fight): update it without replaying the entrance
local function ShowWindow(f, title, tr, tg, tb, body, life, sub, refresh)
    refresh = refresh and f:IsShown()
    local keepAnim, keepT, keepA = f.anim, f.t, f:GetAlpha()
    StyleWindow(f)
    f.title:SetText(title)
    f.title:SetTextColor(tr, tg, tb)
    f.body:SetText(body)
    f.body:ClearAllPoints()
    f.body:SetPoint("TOPLEFT", 18, f.ugly and -68 or -50)
    f.body:SetPoint("RIGHT", -18, 0)
    f:SetHeight(f.body:GetStringHeight() + (f.ugly and 112 or 96))
    if f.ugly then
        f.title:SetFont(font, 30, "THICKOUTLINE")
        f.glow:SetVertexColor(tr, tg, tb, 0.35)
        f.sub:SetText(sub or "")
        f.sub:SetTextColor(0.75, 0.75, 0.8)
    else
        f.title:SetFont(font, 26, "THICKOUTLINE")
    end
    f.life = life
    if refresh then
        f.anim, f.t = math.max(keepAnim or 0, 2), keepT or 0
        f:SetAlpha(keepA)
    else
        f.t = 0
        f:SetAlpha(f.ugly and 0 or 1)
    end
    f:Show()
end

---------------------------------------------------------------------------
-- The "ugly" battle summary: title + rank badge, three big counting tiles, stat rows, loot icons
---------------------------------------------------------------------------
local RANK_COLORS = { S = { 1, 0.31, 0.85 }, A = { 1, 0.82, 0 }, B = { 0.61, 1, 0.48 }, C = { 0.48, 0.72, 1 }, D = { 0.67, 0.67, 0.67 } }

local function Tile(f, i)
    local t = f.tiles[i]
    if t then return t end
    t = CreateFrame("Frame", nil, f)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    t.top = t:CreateTexture(nil, "BORDER")
    t.top:SetPoint("TOPLEFT") t.top:SetPoint("TOPRIGHT") t.top:SetHeight(2)
    t.label = t:CreateFontString(nil, "OVERLAY")
    t.label:SetFont(font, 9, "OUTLINE")
    t.label:SetPoint("TOPLEFT", 7, -6)
    t.label:SetTextColor(0.7, 0.7, 0.75)
    t.value = t:CreateFontString(nil, "OVERLAY")
    t.value:SetFont(font, 19, "OUTLINE")
    t.value:SetPoint("BOTTOMLEFT", 7, 6)
    f.tiles[i] = t
    return t
end

local function StatRow(f, i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, f)
    r:SetHeight(17)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.label:SetPoint("LEFT")
    r.label:SetTextColor(0.65, 0.65, 0.72)
    r.value = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.value:SetPoint("RIGHT")
    r.line = r:CreateTexture(nil, "BORDER")
    r.line:SetPoint("BOTTOMLEFT") r.line:SetPoint("BOTTOMRIGHT") r.line:SetHeight(1)
    r.line:SetColorTexture(1, 1, 1, 0.07)
    f.rows[i] = r
    return r
end

local function LootIcon(f, i)
    local b = f.icons[i]
    if b then return b end
    b = CreateFrame("Button", nil, f)
    b:SetSize(28, 28)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", -1, 1)
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.icons[i] = b
    return b
end

local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function FormatMoney(c)
    if c <= 0 then return nil end
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if cp > 0 then out[#out + 1] = cp .. "|cffeda55fc|r" end
    return table.concat(out, " ")
end


local function RenderUglySummary(S, f, dead, perfect, dur, money, rank, Fmt, refresh)
    local r, g, b = ns.BorderRGB()
    local tr, tg, tb = 1, 0.82, 0.3
    local title, sub = "VICTORY", ("STAGE CLEAR  -  %d:%02d"):format(math.floor(dur / 60), math.floor(dur % 60))
    if dead then
        title, sub, tr, tg, tb = "DEFEATED", "BETTER LUCK NEXT PULL", 1, 0.3, 0.3
    elseif perfect then
        title, sub, tr, tg, tb = "PERFECT", ("FLAWLESS  -  NO DAMAGE TAKEN  -  %d:%02d"):format(math.floor(dur / 60), math.floor(dur % 60)), 0.55, 1, 1
    end
    ShowWindow(S, title, tr, tg, tb, "", F().summary.secs, sub, refresh)
    S.body:Hide()
    local W = S:GetWidth()

    -- rank badge
    if rank and not dead then
        local c = RANK_COLORS[rank] or RANK_COLORS.D
        S.badge.ring:SetVertexColor(c[1], c[2], c[3], 1)
        S.badge.fill:SetVertexColor(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, 0.95)
        S.badge.letter:SetText(rank)
        S.badge.letter:SetTextColor(c[1], c[2], c[3])
        S.badge.cap:SetTextColor(c[1], c[2], c[3])
        S.badge:SetScale(1.8) S.badge:SetAlpha(0)
        S.badge:Show()
    else
        S.badge:Hide()
    end

    -- the three headline numbers: the first three of these that happened
    local picks = {}
    local function pick(label, value, fmt) if value and value > 0 and #picks < 3 then picks[#picks + 1] = { label, value, fmt } end end
    local plain = function(v) return Fmt(v) end
    pick("DAMAGE", f.dealt, plain)
    pick("EXP", f.xp, function(v) return "+" .. Fmt(v) end)
    if F().score.enabled then pick("SCORE", f.score, function(v) return "+" .. Fmt(v) end) end
    pick("HEALING", f.healed, plain)
    pick("KILLS", f.kills, plain)
    local used = {}
    for _, p in ipairs(picks) do used[p[1]] = true end
    local tw = (W - 36 - 2 * 8) / 3
    for i = 1, 3 do
        local t = Tile(S, i)
        local p = picks[i]
        if p then
            t:ClearAllPoints()
            t:SetSize(tw, 46)
            t:SetPoint("TOPLEFT", 18 + (i - 1) * (tw + 8), -72)
            t.bg:SetColorTexture(r * 0.12, g * 0.12, b * 0.12, 0.9)
            t.top:SetColorTexture(r, g, b, 0.9)
            t.label:SetText(p[1])
            t.target, t.fmt = p[2], p[3]
            t.value:SetText(p[3](0))
            t.value:SetTextColor(p[1] == "EXP" and 0.61 or 1, p[1] == "EXP" and 1 or 1, p[1] == "EXP" and 0.48 or 1)
            t:Show()
        else
            t.target = nil
            t:Hide()
        end
    end
    local y = (#picks > 0) and -128 or -72

    -- the rest as rows
    local rows = {}
    local function row(label, value) rows[#rows + 1] = { label, value } end
    if not used.DAMAGE and f.dealt > 0 then row("Damage dealt", Fmt(f.dealt)) end
    row("Damage taken", ns.FunTakenText(f, Fmt, "|cff55ff55none|r"))
    if not used.HEALING and f.healed > 0 then row("Healing taken", Fmt(f.healed)) end
    row("Spells cast", f.casts)
    if f.crits > 0 then row("Critical hits", "|cffffd200" .. f.crits .. "|r") end
    if not used.KILLS and f.kills > 0 then row("Enemies defeated", f.kills) end
    if f.bestCombo >= 2 then row("Best combo", "|cffff4fd8x" .. f.bestCombo .. "|r") end
    local m = FormatMoney(money)
    if m then row("Gold", m) end
    if not used.EXP and f.xp > 0 then row("EXP", "|cff9cff7a+" .. Fmt(f.xp) .. "|r") end
    for i, rr in ipairs(rows) do
        local sr = StatRow(S, i)
        sr:ClearAllPoints()
        sr:SetPoint("TOPLEFT", 18, y)
        sr:SetPoint("RIGHT", -18, 0)
        sr.label:SetText(rr[1])
        sr.value:SetText(rr[2])
        sr:Show()
        y = y - 18
    end
    for i = #rows + 1, #S.rows do S.rows[i]:Hide() end

    -- loot as icons
    local n = 0
    if #f.loot > 0 then
        y = y - 8
        for i = 1, math.min(8, #f.loot) do
            local s = f.loot[i]
            local link = s:match("|H.-|h.-|h") or s
            local count = s:match("x(%d+)%s*$")
            local _, _, quality, _, _, _, _, _, _, icon = GII(link)
            if icon then
                n = n + 1
                local ib = LootIcon(S, n)
                ib:ClearAllPoints()
                ib:SetPoint("TOPLEFT", 18 + (n - 1) * 32, y)
                ib.icon:SetTexture(icon)
                local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
                ib.border:SetColorTexture(qc and qc.r or 0.5, qc and qc.g or 0.5, qc and qc.b or 0.5, 1)
                ib.count:SetText(count and tonumber(count) > 1 and count or "")
                ib.link = link
                ib:Show()
            end
        end
        if n > 0 then y = y - 32 end
    end
    for i = n + 1, #S.icons do S.icons[i]:Hide() end
    S:SetHeight(-y + 42)
end

local summary = Window("UglyUIBattleSummary", 300)
local lvlToast = Window("UglyUILevelUp", 320)
lvlToast.holdCombat = true   -- the countdown waits while you're fighting

-- /ugly levelup: bring the last level-up window back
function ns.ShowLastLevelUp()
    if not lvlToast.last then ns.P("no level-up yet this session.") return end
    ShowWindow(lvlToast, "LEVEL UP!", 1, 0.85, 0.25, lvlToast.last[1], 600, lvlToast.last[2])
end

local function PlaceSummary()
    summary:ClearAllPoints()
    if F().summary.side == "left" then summary:SetPoint("LEFT", UIParent, "LEFT", 30, 60)
    else summary:SetPoint("RIGHT", UIParent, "RIGHT", -30, 60) end
    lvlToast:ClearAllPoints()
    lvlToast:SetPoint("TOP", UIParent, "TOP", 0, -120)
end

---------------------------------------------------------------------------
-- Score & combo
---------------------------------------------------------------------------
local session = { score = 0, combo = 0, best = 0, lastAct = 0, newHigh = false }
local fight
local damaged = {}
local OnDeathFight   -- the Game Over screen takes the fight you died in (set further down)
local COMBO_CALLS = { [5] = "COMBO!", [10] = "SUPER COMBO!", [15] = "STORM COMBO!", [20] = "UGLY COMBO!",
                      [30] = "UNSTOPPABLE!", [50] = "LEGENDARY!" }
local CRIT_CALLS = { "CRITICAL!", "SHOCKING!", "BOOM!", "WALLOP!", "KA-POW!" }

local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
local function HighScores()
    db.highscores = db.highscores or {}
    local k = CharKey()
    db.highscores[k] = db.highscores[k] or { score = 0, combo = 0 }
    return db.highscores[k]
end

local function Mult() return 1 + math.min(4, math.floor(session.combo / 5) * 0.25) end

local hud = CreateFrame("Frame", "UglyUIScoreHUD", UIParent)
hud:SetSize(520, 34)
hud:SetMovable(true)
hud:SetClampedToScreen(true)
hud:Hide()
hud.score = hud:CreateFontString(nil, "OVERLAY")
hud.score:SetFont(font, 20, "THICKOUTLINE")
hud.score:SetPoint("LEFT", 6, 2)
hud.combo = hud:CreateFontString(nil, "OVERLAY")
hud.combo:SetFont(font, 20, "THICKOUTLINE")
hud.combo:SetPoint("CENTER", 0, 2)
hud.hi = hud:CreateFontString(nil, "OVERLAY")
hud.hi:SetFont(font, 20, "THICKOUTLINE")
hud.hi:SetPoint("RIGHT", -6, 2)
hud.timer = hud:CreateTexture(nil, "ARTWORK")
hud.timer:SetPoint("BOTTOM", 0, 0)
hud.timer:SetHeight(3)
ns.CreateMover(hud, "Score", function(p) db.fun.score.point = p end)

local function UpdateHud()
    if not hud:IsShown() then return end
    local hs = HighScores()
    local r, g, b = ns.BorderRGB()
    hud.score:SetText(("|cffff4fd8SCORE|r  %07d"):format(session.score))
    hud.combo:SetText(session.combo >= 2 and ("|cffffd200x%d|r COMBO"):format(session.combo) or "")
    hud.hi:SetText(("|cff4fe8ffHI|r  %07d"):format(math.max(hs.score, session.score)))
    local left = math.max(0, F().score.comboWindow - (GetTime() - session.lastAct))
    local frac = session.combo >= 2 and (left / F().score.comboWindow) or 0
    hud.timer:SetWidth(math.max(0.01, 300 * frac))
    hud.timer:SetColorTexture(r, g, b, 0.9)
end

local function AddScore(pts)
    if not (F() and F().score.enabled) then return end
    pts = math.floor(pts * Mult())
    session.score = session.score + pts
    if fight then fight.score = fight.score + pts end
    local hs = HighScores()
    if session.score > hs.score then
        if hs.score > 0 and not session.newHigh then
            session.newHigh = true
            ns.Banner("NEW HIGH SCORE!", 0.3, 0.95, 1)
            ns.Sfx("highscore", "combos")
            ns.Say("New high score!", "highscore")
        end
        hs.score = session.score
    end
    UpdateHud()
end

local function Act()
    if not (F() and F().score.enabled) then return end
    local now = GetTime()
    if now - session.lastAct > F().score.comboWindow then session.combo = 0 end
    session.combo = session.combo + 1
    session.lastAct = now
    if session.combo > session.best then session.best = session.combo end
    if fight and session.combo > fight.bestCombo then fight.bestCombo = session.combo end
    local hs = HighScores()
    if session.combo > hs.combo then hs.combo = session.combo end
    local call = COMBO_CALLS[session.combo]
    if call then
        ns.Banner(call, 1, 0.6, 0.1, ("x%d"):format(session.combo))
        ns.Sfx("combo", "combos")
        ns.Say(call, "combos")
    end
end

function ns.ResetSessionScore()
    session.score, session.combo, session.best, session.newHigh = 0, 0, 0, false
    UpdateHud()
end

---------------------------------------------------------------------------
-- Combat tracking
---------------------------------------------------------------------------
local lastCast = 0
local moneyAtStart, xpAtStart, levelAtStart

-- a plain number, or 0. Hit amounts can be "secret" (tonumber hands the secret straight back,
-- and adding it up is what errors), so those count as 0.
local function Num(v)
    if ns.IsSecret(v) then return 0 end
    local ok, n = pcall(function() return tonumber(v) or 0 end)
    if not ok or ns.IsSecret(n) then return 0 end
    return n
end

local function StartFight()
    fight = { start = GetTime(), casts = 0, hits = 0, crits = 0, dealt = 0, taken = 0, healed = 0,
              kills = 0, xp = 0, score = 0, bestCombo = 0, loot = {}, hpLost = 0, hurt = false }
    moneyAtStart = GetMoney()
    local hp = UnitHealth("player")
    fight.lastHP = (not ns.IsSecret(hp)) and hp or nil
end

-- damage taken: the hit events can hide amounts (counted as 0), so also count drops in your health bar
local function TakenOf(f)
    return math.max(f.taken or 0, f.hpLost or 0)
end
-- "1,234", or "yes" when you were hit but the game hid how much
local function TakenText(f, Fmt, none)
    if f.taken > 0 then return Fmt(f.taken) end
    if f.hurt then return "|cffff8888hit (amount hidden)|r" end
    return none
end
ns.FunTakenText = TakenText

local function Fmt(n) n = math.floor(n) local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse() return (s:gsub("^,", "")) end

local function RenderSummary(dead, refresh)
    local f = refresh and summary.fight or fight
    if not f then return end
    local dur = f.dur or (GetTime() - f.start)
    local money = f.money or (GetMoney() - (moneyAtStart or GetMoney()))
    local lines = {}
    local function add(label, value) lines[#lines + 1] = ("|cffbcd0ff%s|r  %s"):format(label, value) end
    add("Time", ("%d:%02d"):format(math.floor(dur / 60), math.floor(dur % 60)))
    if f.dealt > 0 then add("Damage dealt", Fmt(f.dealt)) end
    add("Damage taken", TakenText(f, Fmt, "0"))
    if f.healed > 0 then add("Healing taken", Fmt(f.healed)) end
    add("Spells cast", f.casts)
    if f.crits > 0 then add("Critical hits", "|cffffd200" .. f.crits .. "|r") end
    if f.kills > 0 then add("Enemies defeated", f.kills) end
    if f.xp > 0 then add("EXP", "|cff9cff7a+" .. Fmt(f.xp) .. "|r") end
    local m = FormatMoney(money)
    if m then add("Gold", m) end
    if f.bestCombo >= 2 then add("Best combo", "x" .. f.bestCombo) end
    local rankLetter
    if F().score.enabled then
        local sps0 = f.score / math.max(1, dur)
        rankLetter = sps0 >= 60 and "S" or sps0 >= 40 and "A" or sps0 >= 25 and "B" or sps0 >= 12 and "C" or "D"
    end
    if F().windowStyle == "ugly" then
        RenderUglySummary(summary, f, dead, not f.hurt and f.kills > 0, dur, money, rankLetter, Fmt, refresh)
        summary.fight = f
        return
    end
    if F().score.enabled then
        local sps = f.score / math.max(1, dur)
        local rank = sps >= 60 and "|cffff4fd8S|r" or sps >= 40 and "|cffffd200A|r" or sps >= 25 and "|cff9cff7aB|r"
            or sps >= 12 and "|cff7ab8ffC|r" or "|cffaaaaaaD|r"
        add("Score", "+" .. Fmt(f.score) .. "   Rank " .. rank)
    end
    if #f.loot > 0 then
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cffbcd0ffSpoils|r"
        for i = 1, math.min(6, #f.loot) do lines[#lines + 1] = "  " .. f.loot[i] end
    end
    local perfect = not f.hurt and f.kills > 0
    if dead then
        ShowWindow(summary, "DEFEAT...", 1, 0.35, 0.35, table.concat(lines, "\n"), F().summary.secs, nil, refresh)
    else
        ShowWindow(summary, perfect and "PERFECT VICTORY!" or "VICTORY!", 1, 0.85, 0.25, table.concat(lines, "\n"), F().summary.secs, nil, refresh)
    end
    summary.fight = f
end

local function EndFight()
    local f = fight
    if not f then return end
    fight = nil
    f.taken = TakenOf(f)
    if f.taken > 0 then f.hurt = true end
    local S = F().summary
    local dur = GetTime() - f.start
    local dead = UnitIsDeadOrGhost("player")
    f.dur = dur
    f.money = GetMoney() - (moneyAtStart or GetMoney())
    -- combat that flickers on and off after a pull (totems, DoTs, a mob wandering by) isn't a fight:
    -- only fights where you actually hit or killed something (or died) get a window
    if dead and OnDeathFight and OnDeathFight(f) then return end
    local real = f.kills > 0 or f.hits > 0 or f.dealt > 0 or dead
    if not (S.enabled and real and (dur >= S.minFight or f.kills > 0) and (not dead or S.showDefeat)) then return end
    -- a window is still up: fold this fight into it instead of popping a new one
    local prev = summary:IsShown() and summary.fight
    if prev and not dead and prev ~= f then
        for _, k in ipairs({ "casts", "hits", "crits", "dealt", "taken", "healed", "kills", "xp", "score", "dur", "money" }) do
            prev[k] = (prev[k] or 0) + (f[k] or 0)
        end
        prev.bestCombo = math.max(prev.bestCombo or 0, f.bestCombo or 0)
        prev.hurt = prev.hurt or f.hurt
        for _, it in ipairs(f.loot) do table.insert(prev.loot, it) end
        RenderSummary(false, true)
        summary.t = 0
        return
    end
    fight = f
    PlaceSummary()
    RenderSummary(dead)
    fight = nil
    if dead then ns.Sfx("defeat", "victory")
    else
        ns.Sfx("victory", "victory")
        if not f.hurt and f.kills > 0 then ns.Say("Perfect!", "victory") else ns.Say("Victory!", "victory") end
    end
end

-- level up: compare stats before and after
local statSnap
local function SnapStats()
    statSnap = { hp = UnitHealthMax("player"), mp = UnitPowerMax("player", 0) }
    for i = 1, 5 do statSnap[i] = select(2, UnitStat("player", i)) or 0 end
end
local STAT_NAMES = { "STR", "AGI", "STA", "INT", "SPI" }

-- Blizzard's own level-up messages land right on top of ours, and there can be several in a row (the level, new spells,
-- dungeons...). While our level-up window is on, they're see-through until the last one is done. Their frame is left
-- alone otherwise: hiding it or calling its functions can break the messages that come after.
local LEVELTOAST = {}
for n, v in pairs({ LevelUp = 0, LevelUpSpell = 1, LevelUpDungeon = 2, LevelUpRaid = 3, LevelUpPvP = 4, LevelUpOther = 15 }) do
    LEVELTOAST[Enum and Enum.EventToastEventType and Enum.EventToastEventType[n] or v] = true
end
local cover = CreateFrame("Frame")
cover:Hide()
local covered = {}
local function LevelToast(f)   -- is it showing a level-up message? nil = can't tell
    local t = f.currentDisplayingToast
    local info = type(t) == "table" and t.toastInfo
    local kind = type(info) == "table" and ns.Known(info.eventType)
    if kind == nil or kind == false then return nil end
    return LEVELTOAST[kind] or false
end
local function Cover()
    local now, left = GetTime(), false
    for _, n in ipairs({ "LevelUpDisplay", "EventToastManagerFrame" }) do
        local f = _G[n]
        if f and f.SetAlpha then
            local level = LevelToast(f)
            local hide = level or (level == nil and now < cover.till)
            if now > cover.max then hide = false end
            if hide then
                covered[f] = true
                f:SetAlpha(0)
                if f:IsShown() then left = true end
            elseif covered[f] then
                covered[f] = nil
                f:SetAlpha(1)
            end
        end
    end
    if now >= cover.till and not left then
        for f in pairs(covered) do f:SetAlpha(1) end
        wipe(covered)
        cover:Hide()
    end
end
cover:SetScript("OnUpdate", function() ns.Guard("Fanfare", Cover) end)
local function HideBlizzardLevelUp()
    local L = F().levelup
    cover.till = GetTime() + math.max(15, math.min(L.secs or 30, 30))   -- as long as ours can be up
    cover.max = GetTime() + 90
    cover:Show()
    Cover()
end

local function LevelUp(level)
    if F().levelup.enabled and F().levelup.hideGame ~= false then ns.Guard("Fanfare", HideBlizzardLevelUp) end
    C_Timer.After(0.6, function()
        local L = F().levelup
        local lines = { ("|cffffffff%s reached level %d!|r"):format(UnitName("player") or "You", level), " " }
        if statSnap then
            local parts = {}
            local dhp = UnitHealthMax("player") - statSnap.hp
            local dmp = UnitPowerMax("player", 0) - statSnap.mp
            if dhp > 0 then parts[#parts + 1] = "|cff9cff7aHP +" .. dhp .. "|r" end
            if dmp > 0 then parts[#parts + 1] = "|cff7ab8ffMP +" .. dmp .. "|r" end
            lines[#lines + 1] = table.concat(parts, "    ")
            local st = {}
            for i = 1, 5 do
                local now = select(2, UnitStat("player", i)) or 0
                if now - statSnap[i] > 0 then st[#st + 1] = STAT_NAMES[i] .. " +" .. (now - statSnap[i]) end
            end
            if #st > 0 then lines[#lines + 1] = table.concat(st, "   ") end
        end
        if level >= 10 then
            lines[#lines + 1] = "|cffffd200Talent point +1|r"
            local nextT = ns.TalentNextText and ns.TalentNextText()
            if nextT then lines[#lines + 1] = "Suggested: |cffffd200" .. nextT .. "|r  (press N)" end
        end
        lines[#lines + 1] = " "
        lines[#lines + 1] = "|cffbcd0ffVisit your trainer for new spells.|r"
        lvlToast.last = { table.concat(lines, "\n"), ("YOU ARE NOW LEVEL %d"):format(level) }
        if L.enabled then ShowWindow(lvlToast, "LEVEL UP!", 1, 0.85, 0.25, lvlToast.last[1], L.secs, lvlToast.last[2]) end
        if not L.enabled then ns.Banner("LEVEL UP!", 1, 0.85, 0.25, "Level " .. level) end   -- same spot as the window: one or the other
        ns.Sfx("levelup", "levelup")
        ns.Say("Level up!", "levelup")
        AddScore(1000)
        SnapStats()
    end)
end

local LOOT_SELF = LOOT_ITEM_SELF and LOOT_ITEM_SELF:gsub("%%s", "(.+)"):gsub("%.$", "%%.?") or "You receive loot: (.+)"
local LOOT_SELF_MULTI = LOOT_ITEM_SELF_MULTIPLE and LOOT_ITEM_SELF_MULTIPLE:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)"):gsub("%.$", "%%.?")

local ev = CreateFrame("Frame")
local registered = false
local lastXP

ev:SetScript("OnEvent", function(_, event, ...)
    if not db then return end
    if event == "PLAYER_REGEN_DISABLED" then
        StartFight()
    elseif event == "PLAYER_REGEN_ENABLED" then
        EndFight()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit ~= "player" or spellID == 6603 then return end
        lastCast = GetTime()
        if fight then fight.casts = fight.casts + 1 end
        Act()
        AddScore(10)
    elseif event == "UNIT_COMBAT" then
        local unit, action, flag, amount = ...
        if ns.IsSecret(action) then return end      -- dungeon: hit type hidden, skip scoring this hit
        if ns.IsSecret(flag) then flag = nil end
        if unit == "target" and action == "WOUND" then
            local mine = (GetTime() - lastCast < 1.2) or (IsCurrentSpell and IsCurrentSpell(6603))
            if not mine then return end
            local guid = ns.Known(UnitGUID("target"))   -- hidden in some places: can't be used as a key then
            if guid then damaged[guid] = true end
            if fight then fight.hits = fight.hits + 1 fight.dealt = fight.dealt + Num(amount) end
            Act()
            AddScore(5)
            if flag == "CRITICAL" then
                if fight then fight.crits = fight.crits + 1 end
                AddScore(40)
                local C = F().crit
                local call = CRIT_CALLS[math.random(#CRIT_CALLS)]
                if C.banner then ns.Banner(call, 1, 0.25, 0.2, tostring(amount or "")) end
                if C.sound then ns.Sfx("crit", "crits") end
                ns.Say(call, "crits")
            end
        elseif unit == "player" then
            if action == "WOUND" and fight then
                fight.taken = fight.taken + Num(amount)
                if action ~= nil then fight.hurt = true end
            elseif action == "HEAL" and fight then fight.healed = fight.healed + Num(amount) end
        end
    elseif event == "UNIT_HEALTH" or event == "PLAYER_TARGET_CHANGED" then
        local unit = ...
        if event == "UNIT_HEALTH" and unit == "player" then
            if fight then
                local hp = UnitHealth("player")
                if not ns.IsSecret(hp) and type(hp) == "number" then
                    if fight.lastHP and hp < fight.lastHP then
                        fight.hpLost = (fight.hpLost or 0) + (fight.lastHP - hp)
                        fight.hurt = true
                    end
                    fight.lastHP = hp
                end
            end
            return
        end
        if event == "UNIT_HEALTH" and unit ~= "target" then return end
        local guid = ns.Known(UnitGUID("target"))   -- hidden in some places: can't be used as a key then
        if guid and damaged[guid] and UnitIsDead("target") then
            damaged[guid] = nil
            if fight then fight.kills = fight.kills + 1 end
            if ns.Hype then ns.Hype(0.5) end
            -- a kill at the end of a combo: the bigger the combo, the bigger the finisher
            local n = session.combo or 0
            if n >= 6 then
                ns.Say(n >= 25 and "Obliterated!" or n >= 15 and "Overkill!" or n >= 10 and "Finished!" or "KO!", "finish")
            end
            AddScore(150 + math.max(0, (UnitLevel("target") or 0) - UnitLevel("player")) * 30)
        end
    elseif event == "PLAYER_XP_UPDATE" then
        local xp = UnitXP("player")
        if lastXP and xp > lastXP then
            local gain = xp - lastXP
            if fight then fight.xp = fight.xp + gain end
            if summary:IsShown() and summary.fight then summary.fight.xp = summary.fight.xp + gain end
            AddScore(gain / 2)
        end
        lastXP = xp
    elseif event == "PLAYER_LEVEL_UP" then
        local level = ...
        lastXP = 0
        LevelUp(level)
    elseif event == "CHAT_MSG_LOOT" then
        local msg = ...
        local item = msg:match(LOOT_SELF_MULTI or "^$") or msg:match(LOOT_SELF)
        if item then
            local target = fight or (summary:IsShown() and summary.fight)
            if target then
                table.insert(target.loot, item)
                if not fight and summary:IsShown() then RenderSummary(false, true) end
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        lastXP = UnitXP("player")
        SnapStats()
    end
end)

-- keep the HUD's combo timer moving
local tick = 0
hud:SetScript("OnUpdate", function(_, dt)
    tick = tick + dt
    if tick < 0.05 then return end
    tick = 0
    if session.combo > 0 and GetTime() - session.lastAct > F().score.comboWindow then session.combo = 0 end
    UpdateHud()
end)


---------------------------------------------------------------------------
-- GAME OVER: an arcade death screen in place of Blizzard's release / rez / corpse popups
---------------------------------------------------------------------------
local SUPPRESS = { DEATH = true, RESURRECT = true, RESURRECT_NO_SICKNESS = true, RESURRECT_NO_TIMER = true,
                   RECOVER_CORPSE = true, RECOVER_CORPSE_INSTANCE = true }
local TAGLINES = { "You died.", "The floor was lava.", "Skill issue.", "That mob had a family too.", "Respawn imminent.",
                   "Pull fewer next time.", "Durability -10%. Pride -100%.", "Have you tried not dying?", "Wasted.",
                   "The spirit healer sends her regards." }
local go = CreateFrame("Frame", "UglyUIGameOver", UIParent)
go:SetAllPoints(UIParent)
go:SetFrameStrata("FULLSCREEN_DIALOG")
go:Hide()
go.shade = go:CreateTexture(nil, "BACKGROUND", nil, -8)
go.shade:SetAllPoints()
go.shade:SetColorTexture(0, 0, 0, 1)
go.redTop = go:CreateTexture(nil, "BACKGROUND", nil, -7)
go.redTop:SetPoint("TOPLEFT") go.redTop:SetPoint("TOPRIGHT") go.redTop:SetHeight(220)
go.redBot = go:CreateTexture(nil, "BACKGROUND", nil, -7)
go.redBot:SetPoint("BOTTOMLEFT") go.redBot:SetPoint("BOTTOMRIGHT") go.redBot:SetHeight(220)
for _, t in ipairs({ go.redTop, go.redBot }) do t:SetColorTexture(1, 1, 1, 1) end
if go.redTop.SetGradient and CreateColor then
    go.redTop:SetGradient("VERTICAL", CreateColor(0.5, 0, 0, 0), CreateColor(0.5, 0, 0, 0.55))
    go.redBot:SetGradient("VERTICAL", CreateColor(0.5, 0, 0, 0.55), CreateColor(0.5, 0, 0, 0))
else
    go.redTop:SetColorTexture(0.5, 0, 0, 0.25) go.redBot:SetColorTexture(0.5, 0, 0, 0.25)
end

go.letters = {}
for i = 1, 10 do
    local l = go:CreateFontString(nil, "OVERLAY")
    l:SetFont(font, 78, "THICKOUTLINE")
    l:SetShadowOffset(4, -4)
    l:SetShadowColor(0, 0, 0, 1)
    go.letters[i] = l
end
go.tag = go:CreateFontString(nil, "OVERLAY")
go.tag:SetFont(font, 16, "OUTLINE")
go.tag:SetPoint("CENTER", 0, 112)
go.tag:SetTextColor(0.85, 0.8, 0.8)

-- score card
local card = CreateFrame("Frame", nil, go)
card:SetSize(400, 150)
card:SetPoint("CENTER", 0, 10)
card:EnableMouse(true)
go.card = card
card.edge = card:CreateTexture(nil, "BACKGROUND", nil, -2) card.edge:SetAllPoints()
card.inner = card:CreateTexture(nil, "BACKGROUND", nil, -1)
card.inner:SetPoint("TOPLEFT", 2, -2) card.inner:SetPoint("BOTTOMRIGHT", -2, 2)
card.inner:SetColorTexture(0.02, 0.02, 0.03, 0.92)
card.art = card:CreateTexture(nil, "ARTWORK")
card.art:SetPoint("TOPLEFT", 2, -2) card.art:SetPoint("TOPRIGHT", -2, -2) card.art:SetHeight(14)
card.rows = {}
for i = 1, 5 do
    local k = card:CreateFontString(nil, "OVERLAY")
    k:SetFont(font, 15, "OUTLINE")
    k:SetPoint("TOPLEFT", 26, -22 - (i - 1) * 24)
    local v = card:CreateFontString(nil, "OVERLAY")
    v:SetFont(font, 17, "OUTLINE")
    v:SetPoint("TOPRIGHT", -26, -21 - (i - 1) * 24)
    card.rows[i] = { k = k, v = v }
end

go.cont = go:CreateFontString(nil, "OVERLAY")
go.cont:SetFont(font, 30, "THICKOUTLINE")
go.cont:SetPoint("TOP", card, "BOTTOM", 0, -16)
go.cont:SetTextColor(1, 0.82, 0.1)

local function BigButton(label, w)
    local b = CreateFrame("Button", nil, go)
    b:SetSize(w, 40)
    b.edge = b:CreateTexture(nil, "BACKGROUND", nil, -2) b.edge:SetAllPoints()
    b.bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.bg:SetPoint("TOPLEFT", 2, -2) b.bg:SetPoint("BOTTOMRIGHT", -2, 2)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT") b.hl:SetAllPoints(b.bg) b.hl:SetColorTexture(1, 1, 1, 0.12)
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetFont(font, 20, "THICKOUTLINE")
    b.text:SetPoint("CENTER", 0, 1)
    b.text:SetText(label)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.sub:SetPoint("TOP", b, "BOTTOM", 0, -4)
    b.sub:SetTextColor(0.75, 0.75, 0.8)
    b:SetScript("OnEnter", function(self) self.text:SetText("> " .. self.label .. " <") end)
    b:SetScript("OnLeave", function(self) self.text:SetText(self.label) end)
    b.label = label
    return b
end
go.yes = BigButton("CONTINUE", 190)
go.yes:SetPoint("TOPRIGHT", go.cont, "BOTTOM", -10, -14)
go.no = BigButton("QUIT", 190)
go.no:SetPoint("TOPLEFT", go.cont, "BOTTOM", 10, -14)
go.alt = CreateFrame("Button", nil, go)
go.alt:SetSize(260, 18)
go.alt:SetPoint("TOP", go.cont, "BOTTOM", 0, -86)
go.alt.text = go.alt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
go.alt.text:SetPoint("CENTER")
go.alt:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
go.alt:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0) end)
go.hide = CreateFrame("Button", nil, go)
go.hide:SetSize(120, 18)
go.hide:SetPoint("TOP", go.alt, "BOTTOM", 0, -6)
go.hide.text = go.hide:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
go.hide.text:SetPoint("CENTER")
go.hide.text:SetText("hide this screen")
go.hide:SetScript("OnEnter", function(self) self.text:SetTextColor(0.9, 0.9, 0.9) end)
go.hide:SetScript("OnLeave", function(self) self.text:SetTextColor(0.5, 0.5, 0.5) end)

local function SelfRes()
    if C_DeathInfo and type(C_DeathInfo.GetSelfResurrectOptions) == "function" then
        local ok, opts = pcall(C_DeathInfo.GetSelfResurrectOptions)
        if ok and type(opts) == "table" then
            for _, o in ipairs(opts) do
                if type(o) == "table" and o.canUse and o.name then
                    return o.name, function() C_DeathInfo.UseSelfResurrectOption(o.optionType, o.id) end
                end
            end
        end
    end
    if type(HasSoulstone) == "function" then
        local ok, txt = pcall(HasSoulstone)
        if ok and type(txt) == "string" and txt ~= "" then return txt, function() UseSoulstone() end end
    end
end

local function RezOffer()
    if type(ResurrectGetOfferer) == "function" then
        local ok, who = pcall(ResurrectGetOfferer)
        if ok and type(who) == "string" and who ~= "" then return who end
        if ok then return nil end
    end
    return go.offer
end

local function CorpseDelay()
    local ok, d = pcall(GetCorpseRecoveryDelay)
    return (ok and type(d) == "number") and d or 0
end

-- the choices for right now: primary (CONTINUE) and one alternative
local function Options()
    if go.test then return { "Release spirit (preview)", function() go:Hide() end } end
    local list = {}
    local who = RezOffer()
    if who then list[#list + 1] = { "Accept resurrection from " .. who, function() AcceptResurrect() end } end
    if go.mode == "corpse" then
        local d = CorpseDelay()
        list[#list + 1] = { d > 0 and ("Revive at your body in %ds"):format(math.ceil(d)) or "Revive at your body",
                            function() if CorpseDelay() <= 0 then RetrieveCorpse() end end, d > 0 }
    elseif UnitIsDead("player") and not UnitIsGhost("player") then
        local name, use = SelfRes()
        if name then list[#list + 1] = { name, use } end
        list[#list + 1] = { "Release spirit", function() RepopMe() end }
    end
    return list[1], list[2]
end

local function SetTitle(text)
    local n, w = #text, 0
    for i, l in ipairs(go.letters) do
        local c = text:sub(i, i)
        l:SetText(c)
        l:SetShown(i <= n)
        l.w = (c == " ") and 30 or math.max(30, l:GetStringWidth())
        if i <= n then w = w + l.w + 4 end
    end
    local x = -w / 2
    for i = 1, n do
        local l = go.letters[i]
        l.x = x + l.w / 2
        x = x + l.w + 4
    end
end

local function Refresh()
    local hs = HighScores()
    local f = go.fight
    local r, g, b = ns.BorderRGB()
    card.edge:SetColorTexture(r, g, b, 0.9)
    local art = (db.viewport and db.viewport.art) or "lightning"
    if art == "none" then art = "lightning" end
    card.art:SetTexture(ns.ArtTexture(art, 1, false), "REPEAT", "CLAMP")
    card.art:SetBlendMode(ns.ArtBlend(art))
    if ns.ArtBaked(art) then card.art:SetVertexColor(1, 1, 1, 0.9) else card.art:SetVertexColor(r, g, b, 0.9) end
    local rows = {
        { "SCORE", ("%07d"):format(math.floor(session.score)), { 1, 0.31, 0.85 } },
        { "HI-SCORE", ("%07d"):format(math.floor(math.max(hs.score, session.score))), { 0.31, 0.91, 1 } },
        { "BEST COMBO", "x" .. (session.best or 0), { 1, 0.82, 0 } },
        { "LAST FIGHT", f and (("+%s  ·  %d kill%s"):format(Fmt(f.score or 0), f.kills or 0, (f.kills == 1) and "" or "s")) or "-", { 0.61, 1, 0.48 } },
        { "DEATHS", (hs.sessionDeaths or 0) .. "   |cff8888a0all-time " .. (hs.deaths or 0) .. "|r", { 1, 0.35, 0.35 } },
    }
    for i, row in ipairs(card.rows) do
        local d = rows[i]
        row.k:SetText(d[1]) row.k:SetTextColor(0.74, 0.8, 1)
        row.v:SetText(d[2]) row.v:SetTextColor(d[3][1], d[3][2], d[3][3])
    end
    local yes, alt = Options()
    go.choice, go.altChoice = yes, alt
    go.yes.sub:SetText(yes and yes[1] or "")
    go.yes:SetEnabled(yes ~= nil and not yes[3])
    go.yes:SetAlpha((yes and not yes[3]) and 1 or 0.45)
    go.alt:SetShown(alt ~= nil)
    if alt then go.alt.text:SetText("or: " .. alt[1]) go.alt.text:SetTextColor(1, 0.82, 0) end
    for _, bt in ipairs({ go.yes, go.no }) do bt.edge:SetColorTexture(r, g, b, 1) end
    go.yes.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 0.95)
    go.no.bg:SetColorTexture(0.25, 0.04, 0.04, 0.95)
end

local function HideBlizzardPopups()
    if type(StaticPopup_Hide) ~= "function" then return end
    for which in pairs(SUPPRESS) do pcall(StaticPopup_Hide, which) end
end

local function ShowGameOver(mode, test)
    local G = F() and F().gameover
    if not (G and G.enabled) and not test then return end
    go.mode, go.test, go.userHidden = mode, test, false
    go.no.armed = nil go.no.label = "QUIT" go.no.text:SetText("QUIT")
    go.no.sub:SetText("exit the game")
    local fresh = not go:IsShown()
    SetTitle(mode == "corpse" and "CONTINUE?" or "GAME OVER")
    go.tag:SetText(mode == "corpse" and "You found your body." or TAGLINES[math.random(#TAGLINES)])
    go.cont:SetShown(mode ~= "corpse")
    Refresh()
    if fresh then
        go.t, go.count, go.tick = 0, 9, 0
        go:SetAlpha(1)
        go:Show()
        if mode ~= "corpse" then
            ns.Sfx("defeat", "victory")
            ns.Say("Game over", "victory")
        else ns.Say("Continue?", "victory") end
    end
    if not test then HideBlizzardPopups() end
end
ns.ShowGameOver = ShowGameOver

function ns.GameOverTest()
    db = ns.GetDB()
    go.fight = { score = 1520, kills = 2 }
    ShowGameOver("dead", true)
end

-- the fight you died in shows on the card instead of a separate defeat window
OnDeathFight = function(f)
    local G = F() and F().gameover
    if not (G and G.enabled) then return false end
    go.fight = f
    if go:IsShown() then Refresh() end
    return true
end

go.yes:SetScript("OnClick", function()
    local c = go.choice
    if c and not c[3] then c[2]() end
    if go.test then go:Hide() end
end)
go.alt:SetScript("OnClick", function()
    local c = go.altChoice
    if c then c[2]() end
end)
go.no:SetScript("OnClick", function(self)
    if not self.armed then
        self.armed = GetTime()
        self.label = "REALLY QUIT?"
        self.text:SetText(self.label)
        self.sub:SetText("click again to exit the game")
        return
    end
    if go.test then go:Hide() return end
    Quit()
end)
go.hide:SetScript("OnClick", function()
    local mode, test = go.mode, go.test
    go.userHidden = true
    go:Hide()
    if test or type(StaticPopup_Show) ~= "function" then return end
    -- give Blizzard's buttons back so you're never stuck
    local who = RezOffer()
    if who then pcall(StaticPopup_Show, "RESURRECT", who) end
    if mode == "corpse" then pcall(StaticPopup_Show, "RECOVER_CORPSE")
    elseif UnitIsDead("player") then pcall(StaticPopup_Show, "DEATH") end
end)

go:SetScript("OnUpdate", function(self, dt)
    self.t = (self.t or 0) + dt
    local t = self.t
    self.shade:SetAlpha(math.min(0.6, t * 0.8))
    for i, l in ipairs(self.letters) do
        if l:IsShown() then
            local lt = math.max(0, t - (i - 1) * 0.07)
            local p = math.min(1, lt / 0.45)
            local y = 175 + (1 - p) * (1 - p) * 420
            if p >= 1 then y = 175 + math.abs(math.sin(math.min(1, (lt - 0.45) / 0.35) * math.pi)) * 14 * math.max(0, 1 - (lt - 0.45) / 0.35) end
            l:ClearAllPoints()
            l:SetPoint("CENTER", self, "CENTER", l.x or 0, y)
            l:SetAlpha(math.min(1, lt * 4))
            local pulse = 0.75 + 0.25 * math.sin(t * 3 + i * 0.5)
            if self.mode == "corpse" then l:SetTextColor(1, 0.82 * pulse + 0.1, 0.1) else l:SetTextColor(1, 0.15 * pulse, 0.12 * pulse) end
        end
    end
    local show = math.min(1, math.max(0, (t - 0.8) * 3))
    self.card:SetAlpha(show) self.yes:SetAlpha(show * ((self.choice and not self.choice[3]) and 1 or 0.45))
    self.no:SetAlpha(show) self.alt:SetAlpha(show) self.hide:SetAlpha(show) self.tag:SetAlpha(show)
    -- arcade countdown (just for show - nothing happens at zero)
    self.tick = (self.tick or 0) + dt
    if self.tick >= 1 then
        self.tick = self.tick - 1
        self.count = self.count - 1
        if self.count < -2 then self.count = 9 end
        if self.mode == "corpse" or (self.choice and self.choice[3]) then Refresh() end
        if self.no.armed and GetTime() - self.no.armed > 4 then
            self.no.armed = nil self.no.label = "QUIT" self.no.text:SetText("QUIT") self.no.sub:SetText("exit the game")
        end
    end
    if self.count >= 0 then
        self.cont:SetText("CONTINUE?  " .. self.count)
        self.cont:SetAlpha(show * ((math.floor(t * 2) % 2 == 0) and 1 or 0.55))
    else
        self.cont:SetText("INSERT COIN")
        self.cont:SetAlpha(show * ((math.floor(t * 4) % 2 == 0) and 1 or 0.2))
    end
end)

if type(hooksecurefunc) == "function" and type(StaticPopup_Show) == "function" then
    hooksecurefunc("StaticPopup_Show", function(which)
        if SUPPRESS[which] and go:IsShown() and not go.test then
            pcall(StaticPopup_Hide, which)
            Refresh()
        end
    end)
end

local goEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "RESURRECT_REQUEST", "CORPSE_IN_RANGE",
                     "CORPSE_OUT_OF_RANGE", "PLAYER_ENTERING_WORLD" }) do pcall(goEv.RegisterEvent, goEv, e) end
goEv:SetScript("OnEvent", function(_, event, arg1, arg2)
    if not db or not F() then return end
    if event == "PLAYER_ENTERING_WORLD" and arg1 == true and not arg2 then
        HighScores().sessionDeaths = 0   -- logged in (not a /reload or loading screen): new session
    end
    if event == "PLAYER_DEAD" then
        -- saved per character, so /reloads don't reset it; a fresh login starts a new session
        local hs = HighScores()
        hs.sessionDeaths = (hs.sessionDeaths or 0) + 1
        hs.deaths = (hs.deaths or 0) + 1
        go.offer = nil
        if fight then go.fight = fight end
        ShowGameOver("dead")
    elseif event == "RESURRECT_REQUEST" then
        go.offer = arg1
        if not go.userHidden and UnitIsDeadOrGhost("player") then
            if go:IsShown() then Refresh() HideBlizzardPopups() else ShowGameOver(UnitIsGhost("player") and "rez" or "dead") end
        end
    elseif event == "CORPSE_IN_RANGE" then
        if not go.userHidden then ShowGameOver("corpse") end
    elseif event == "CORPSE_OUT_OF_RANGE" then
        if go.mode == "corpse" and not go.test then go:Hide() end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_ENTERING_WORLD" then
        if not UnitIsDeadOrGhost("player") then
            go.offer = nil
            if not go.test then go:Hide() end
            go.userHidden = false
        elseif event == "PLAYER_ALIVE" and go.mode ~= "corpse" and not go.test then
            go:Hide()   -- released: you're a ghost now, run back
            go.userHidden = false
        end
    end
end)

function ns.FanfareTest()
    db = ns.GetDB()
    ns.Banner("SHOCKING!", 1, 0.25, 0.2, "1,337")
    ns.Sfx("crit", "crits")
    ns.Say("Shocking!", "crits")
    C_Timer.After(2, function()
        fight = { start = GetTime() - 23, casts = 9, hits = 14, crits = 3, dealt = 1840, taken = 0, healed = 120,
                  kills = 2, xp = 340, score = 1520, bestCombo = 12, loot = { "|cffffffff|Hitem:2589::::::::1:::::::|h[Linen Cloth]|h|r x2", "|cff1eff00|Hitem:2488::::::::1:::::::|h[Gladius]|h|r",
                           "|cff0070dd|Hitem:2042::::::::1:::::::|h[Staff of Westfall]|h|r" } }
        moneyAtStart = GetMoney() - 1234
        PlaceSummary()
        RenderSummary(false)
        ns.Sfx("victory", "victory")
        ns.Say("Perfect!", "victory")
        fight = nil
    end)
end

function M.apply()
    db = ns.GetDB()
    Migrate()
    local FD = db.fun
    if not registered then
        for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_XP_UPDATE",
            "PLAYER_LEVEL_UP", "CHAT_MSG_LOOT", "PLAYER_ENTERING_WORLD" }) do
            pcall(ev.RegisterEvent, ev, e)
        end
        ns.RegUnit(ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
        ns.RegUnit(ev, "UNIT_COMBAT", "player", "target")
        ns.RegUnit(ev, "UNIT_HEALTH", "player", "target")
        registered = true
        lastXP = UnitXP("player")
        SnapStats()
    end
    hud:SetShown(FD.score.enabled and FD.score.hud)
    local p = FD.score.point
    hud:ClearAllPoints()
    hud:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    hud.timer:SetWidth(1)
    PlaceSummary()
    UpdateHud()
end

function M.resetPositions()
    db = ns.GetDB()
    db.fun.score.point = CopyTable(M.defaults.score.point)
end
