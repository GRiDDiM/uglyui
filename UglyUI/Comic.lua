-- UglyUI - comic book bubbles: when the announcer calls something out, it pops up in an action bubble somewhere around you.
-- ns.Say (Shared.lua) calls ns.Comic(text, category, level). Settings fun.voice.comic / comicSize, on the Sound & Voice tab.
-- Art: media/Comic1-3.tga (white shapes, tinted here; made by tools/comicart.py). Font: Bangers, SIL Open Font License
-- (media/Bangers-OFL.txt).

local ADDON, ns = ...
local FONT, BACKUP = ns.MEDIA .. "Bangers.ttf", "Fonts\\SKURRI.TTF"
local WHITE, YELLOW = { 1, 1, 1 }, { 1, 0.94, 0.24 }
-- outer color, inner color, letters, shapes that fit (1 = spiky, 2 = fine spikes, 3 = cloud)
local LOOK = {
    crits     = { { { 1, 0.25, 0.1 }, { 1, 0.9, 0.15 }, WHITE }, { { 1, 0.55, 0.05 }, { 1, 0.96, 0.5 }, WHITE }, shapes = { 1, 2 } },
    combos    = { { { 0.15, 0.5, 1 }, { 0.5, 0.95, 1 }, WHITE }, { { 0.85, 0.15, 0.75 }, { 1, 0.65, 0.95 }, WHITE }, shapes = { 1, 2 } },
    finish    = { { { 1, 0.85, 0.1 }, { 0.95, 0.15, 0.1 }, YELLOW }, { { 0.55, 0.1, 0.8 }, { 1, 0.45, 0.1 }, YELLOW }, shapes = { 1, 2 } },
    victory   = { { { 0.2, 0.8, 0.3 }, { 1, 1, 0.75 }, WHITE }, shapes = { 3, 2 } },
    levelup   = { { { 1, 0.6, 0.1 }, { 1, 0.95, 0.5 }, WHITE }, shapes = { 3, 2 } },
    highscore = { { { 1, 0.6, 0.1 }, { 0.45, 0.85, 1 }, YELLOW }, shapes = { 2, 3 } },
    over      = { { { 0.3, 0.3, 0.38 }, { 0.62, 0.55, 0.8 }, WHITE }, shapes = { 3 } },
    other     = { { { 1, 0.15, 0.1 }, { 1, 1, 1 }, { 1, 0.85, 0.1 } }, shapes = { 1 } },
}
local POP, FADE = 0.16, 0.3
local pool, side = {}, 1

local function Update(self, dt)
    self.t = self.t + dt
    local t = self.t
    if t >= self.life + FADE then self:Hide() return end
    -- slams in a bit too big, settles, then floats off
    local s = t < POP and 0.2 + 1.05 * (t / POP) or t < POP * 2 and 1.25 - 0.25 * ((t - POP) / POP) or 1
    local shake = t < 0.45 and self.shake * (1 - t / 0.45) or 0
    local out = math.max(0, t - self.life) / FADE
    self:SetAlpha(1 - out)
    self:SetScale(s * (1 + out * 0.15))
    -- the offset is in the bubble's own scale
    local k = self:GetScale()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "CENTER", (self.x + math.sin(t * 70) * shake) / k, (self.y + math.cos(t * 57) * shake + out * 18) / k)
end

local function Bubble()
    local old
    for _, b in ipairs(pool) do
        if not b:IsShown() then return b end
        if not old or b.t > old.t then old = b end
    end
    if #pool >= 3 then return old end
    local b = CreateFrame("Frame", nil, UIParent)
    b:SetFrameStrata("HIGH")
    b:EnableMouse(false)
    b:Hide()
    b.a = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.a:SetPoint("CENTER")
    b.b = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    b.b:SetPoint("CENTER")
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetPoint("CENTER", 0, 1)
    b.text:SetJustifyH("CENTER")
    b.text:SetShadowColor(0, 0, 0, 1)
    b.text:SetShadowOffset(3, -3)
    b:SetScript("OnUpdate", Update)
    pool[#pool + 1] = b
    return b
end

local function Font(fs, size)
    local ok, set = pcall(fs.SetFont, fs, FONT, size, "THICKOUTLINE")
    if not ok or set == false then fs:SetFont(BACKUP, size, "THICKOUTLINE") end
end

-- lv = how worked up the announcer is (1-3): bigger, shakier, stays longer
function ns.Comic(text, cat, lv)
    local db = ns.GetDB and ns.GetDB()
    local V = db and db.fun and db.fun.voice
    if not V or V.comic == false or type(text) ~= "string" or text == "" then return end
    lv = lv or 2
    local look = LOOK[(text == "Game over" or text == "Continue?") and "over" or cat or "other"] or LOOK.other
    local c = look[math.random(#look)]
    local b = Bubble()
    local w = math.floor((V.comicSize or 1) * (lv == 3 and 300 or lv == 1 and 220 or 260))
    local say = text:upper()
    if #say > 9 then say = say:gsub("^(.-%s?%S*)%s+(%S+)$", "%1\n%2") end   -- two lines: the last word goes under the rest
    local shape = ns.MEDIA .. "Comic" .. look.shapes[math.random(#look.shapes)] .. ".tga"
    local tilt = math.rad(math.random(4, 13)) * (math.random(2) == 1 and 1 or -1)
    b:SetSize(w, w)
    b.a:SetTexture(shape)
    b.a:SetSize(w, w)
    b.a:SetRotation(tilt)
    b.a:SetVertexColor(c[1][1], c[1][2], c[1][3])
    b.b:SetTexture(shape)
    b.b:SetSize(w * 0.78, w * 0.78)
    b.b:SetRotation(shape:find("Comic3", 1, true) and tilt or tilt - 0.24)
    b.b:SetVertexColor(c[2][1], c[2][2], c[2][3])
    b.text:SetText("")
    local lines = say:find("\n", 1, true) and 2 or 1
    local size = math.floor(w * (lines == 2 and 0.17 or 0.25))
    Font(b.text, size)
    b.text:SetText(say)
    local wide = b.text:GetStringWidth() or 0
    if wide > w * 0.6 then Font(b.text, math.max(10, math.floor(size * w * 0.6 / wide))) end
    b.text:SetTextColor(c[3][1], c[3][2], c[3][3])
    if b.text.SetRotation then pcall(b.text.SetRotation, b.text, tilt) end
    -- left and right of you in turn, never over your character, the overlay up top or the bars
    local h = UIParent:GetHeight() or 768
    side = -side
    b.x = side * h * (0.25 + math.random() * 0.17)
    b.y = h * (-0.08 + math.random() * 0.28)
    b.t, b.life, b.shake = 0, lv == 3 and 1.5 or 1.2, lv * 3
    Update(b, 0)
    b:Show()
    if b.Raise then b:Raise() end
end
