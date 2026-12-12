-- UglyUI - Rotation helper
-- Looks at your class, spec, level, the spells you know and what your trainer has waiting, then:
--   * shows what to press in each situation (solo, group, lots of enemies...), best first
--   * shows how it changes once you've trained what's available (and what that costs)
--   * writes the macros for it, and keeps them up to date as you learn new spells
-- Trainer prices come from the Goals module, which notes them whenever you open your class trainer.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "rotation",
    defaults = {
        spec = "Auto",        -- or a spec name
        situation = nil,      -- last situation looked at
        autoUpdate = true,    -- rewrite our macros when you learn spells
        openMacros = true,    -- open WoW's macro window alongside
    },
}
ns.RegisterModule(M)

local CLASS = select(2, UnitClass("player"))
local DATA = ns.ROTATIONS and ns.ROTATIONS[CLASS]

---------------------------------------------------------------------------
-- What you know, what you could learn
---------------------------------------------------------------------------
local function KnownSpells()
    local set = {}
    local function add(n) if type(n) == "string" and n ~= "" then set[n] = true end end
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemName then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
        for l = 1, SB.GetNumSpellBookSkillLines() or 0 do
            local info = SB.GetSpellBookSkillLineInfo(l)
            if info and info.itemIndexOffset and info.numSpellBookItems then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local isFuture = false
                    if future and SB.GetSpellBookItemInfo then
                        local ok, t = pcall(SB.GetSpellBookItemInfo, i, bank)
                        isFuture = ok and type(t) == "table" and t.itemType == future
                    end
                    if not isFuture then
                        local ok, n = pcall(SB.GetSpellBookItemName, i, bank)
                        if ok then add(n) end
                    end
                end
            end
        end
    end
    if not next(set) and GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        local book = BOOKTYPE_SPELL or "spell"
        for t = 1, GetNumSpellTabs() or 0 do
            local _, _, offset, num = GetSpellTabInfo(t)
            for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
                local kind = GetSpellBookItemInfo and GetSpellBookItemInfo(i, book)
                if kind ~= "FUTURESPELL" then add(GetSpellBookItemName(i, book)) end
            end
        end
    end
    return set
end

-- trainer list noted by the Goals module: { [name] = { level, cost, now } } for spells you don't know yet,
-- plus the total for everything you can train right now (new spells and new ranks)
local function Trainable(known)
    local out, total, count = {}, 0, 0
    local g = UglyUICharDB and UglyUICharDB.goals
    local list = g and g.train
    local lvl = UnitLevel("player") or 1
    if type(list) ~= "table" then return out, 0, 0, false end
    for _, s in pairs(list) do
        local now = s.now or (s.l and s.l <= lvl)
        if now then total, count = total + (s.c or 0), count + 1 end
        if s.n and not known[s.n] then
            local cur = out[s.n]
            if not cur or (s.l or 99) < (cur.level or 99) then out[s.n] = { level = s.l, cost = s.c, now = now } end
        end
    end
    return out, total, count, true
end

local function HasDagger()
    local id = GetInventoryItemID and GetInventoryItemID("player", 16)
    if not id then return false end
    local inst = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, _, _, classID, subID = pcall(inst, id)
    return ok and classID == 2 and subID == 15
end

-- the facts one look needs
local function Snapshot()
    local known = KnownSpells()
    local train, cost, count, scanned = Trainable(known)
    return { known = known, train = train, cost = cost, count = count, scanned = scanned,
             dagger = HasDagger(), level = UnitLevel("player") or 1, lookup = {} }
end

-- spells WoW Forever may name differently from the classic name in the rotation data
local ALIASES = {
    ["Fire Nova Totem"] = { "Fire Nova" },
}

-- the name you know a spell by (alias included), or nil. If the spellbook list doesn't have it, ask the
-- game directly - catches spells the book shows differently.
local function KnownAs(snap, spell)
    if snap.known[spell] then return spell end
    for _, a in ipairs(ALIASES[spell] or {}) do if snap.known[a] then return a end end
    local cache = snap.lookup or {}
    snap.lookup = cache
    if cache[spell] ~= nil then return cache[spell] or nil end
    local found
    for _, name in ipairs({ spell, unpack(ALIASES[spell] or {}) }) do
        local id
        if C_Spell and C_Spell.GetSpellInfo then
            local ok, info = pcall(C_Spell.GetSpellInfo, name)
            id = ok and type(info) == "table" and info.spellID or nil
        elseif GetSpellInfo then
            local r = { pcall(GetSpellInfo, name) }
            id = r[1] and r[8] or nil
        end
        if id and ((IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id))) then found = name break end
    end
    cache[spell] = found or false
    return found
end

-- can you cast it now / after training? and why not
local function Status(snap, spell)
    local k = KnownAs(snap, spell)
    if ns.ROTATION_DAGGER[spell] and not snap.dagger then
        return k and "dagger" or "later", "needs a dagger"
    end
    if k then return "known", nil, k end
    local t = snap.train[spell]
    for _, a in ipairs(ALIASES[spell] or {}) do t = t or snap.train[a] end
    if t and t.now then return "train", t.cost end
    if t then return "later", t.level and ("level " .. t.level) or nil end
    return "later"
end

-- returns the name to use in macros (the one you actually know it by)
local function Pick(snap, alts, afterTraining)
    for _, s in ipairs(alts) do
        local st, _, k = Status(snap, s)
        if st == "known" then return k or s, st end
        if afterTraining and st == "train" then return s, st end
    end
end

---------------------------------------------------------------------------
-- Spec
---------------------------------------------------------------------------
local function SpecList()
    local out = {}
    if DATA then for name in pairs(DATA.specs) do out[#out + 1] = name end end
    table.sort(out)
    return out
end

local function TalentSpec()
    if not DATA then return end
    local best, most = nil, 0
    -- the Talents module reads WoW Forever's newer talent system (the old per-tree count is always 0 there)
    if ns.TalentTreesSpent then
        for _, tr in ipairs(ns.TalentTreesSpent()) do
            if DATA.specs[tr.name] and tr.spent > most then best, most = tr.name, tr.spent end
        end
        if best then return best end
    end
    if not (GetNumTalentTabs and GetTalentTabInfo) then return end
    for tab = 1, GetNumTalentTabs() or 0 do
        local r = { pcall(GetTalentTabInfo, tab) }
        local name, spent
        if r[1] then
            if type(r[2]) == "number" and type(r[3]) == "string" then name, spent = r[3], r[6]
            else name, spent = r[2], r[4] end
        end
        if type(spent) == "number" and spent > most and DATA.specs[name] then best, most = name, spent end
    end
    return best
end

local function ActiveSpec()
    if not DATA then return end
    local want = db.rotation.spec
    if want and want ~= "Auto" and DATA.specs[want] then return want, "chosen" end
    local t = TalentSpec()
    if t then return t, "from your talents" end
    return DATA.default, "default (no talent points yet)"
end

---------------------------------------------------------------------------
-- Macros
---------------------------------------------------------------------------
-- fill {Spell} / {Best|Fallback} / {Spell(Rank 1)} from what you have; drop lines that can't be filled
local function Fill(snap, body, afterTraining)
    local out = {}
    for line in (body .. "\n"):gmatch("(.-)\n") do
        if line:find("^/castsequence") then
            local head, rest = line:match("^(/castsequence%s+[^{]*)(.*)$")
            local items = {}
            for alts in (rest or ""):gmatch("{(.-)}") do
                local list, suffix = {}, nil
                for a in alts:gmatch("[^|]+") do
                    local base, rk = a:match("^(.-)(%(.-%))$")
                    list[#list + 1] = base or a
                    suffix = rk or suffix
                end
                local s = Pick(snap, list, afterTraining)
                if s then items[#items + 1] = s .. (suffix or "") end
            end
            if #items > 1 then out[#out + 1] = head .. table.concat(items, ", ")
            elseif #items == 1 then out[#out + 1] = "/cast " .. items[1] end
        else
            local ok = true
            local filled = line:gsub("{(.-)}", function(alts)
                local list, suffix = {}, nil
                for a in alts:gmatch("[^|]+") do
                    local base, rk = a:match("^(.-)(%(.-%))$")
                    list[#list + 1] = base or a
                    suffix = rk or suffix
                end
                local s = Pick(snap, list, afterTraining)
                if not s then ok = false return "" end
                return s .. (suffix or "")
            end)
            if ok then
                out[#out + 1] = filled
            elseif line:find("^#showtooltip") then
                out[#out + 1] = "#showtooltip"
            elseif filled:find("%[") and filled:find(";") then
                -- "/cast [mod:shift] {A}; {B}": keep whichever half still has a spell
                local parts = {}
                for seg in (line:match("^/%a+%s+(.*)$") or ""):gmatch("[^;]+") do
                    local seg2 = seg:gsub("{(.-)}", function(alts)
                        local list = {}
                        for a in alts:gmatch("[^|]+") do list[#list + 1] = a:match("^(.-)%(") or a end
                        local s = Pick(snap, list, afterTraining)
                        local rk = alts:match("(%(.-%))$")
                        return s and (s .. (rk or "")) or "\0"
                    end)
                    if not seg2:find("\0", 1, true) then parts[#parts + 1] = seg2:gsub("^%s+", "") end
                end
                if #parts > 0 then
                    -- a lone half keeps its condition only if it's the plain (last) one
                    local cmd = line:match("^(/%a+)")
                    if #parts == 1 then parts[1] = parts[1]:gsub("^%[mod:%a+%]%s*", "") end
                    out[#out + 1] = cmd .. " " .. table.concat(parts, "; ")
                end
            end
        end
    end
    -- "[mod:shift] X; X" -> "X": a shift half that casts the same as the plain half is pointless
    for i, l in ipairs(out) do
        local cmd, args = l:match("^(/cast)%s+(.*)$")
        if cmd and args:find(";") then
            local segs = {}
            for seg in args:gmatch("[^;]+") do segs[#segs + 1] = seg:gsub("^%s+", ""):gsub("%s+$", "") end
            local last = segs[#segs]
            local keep = {}
            for k, seg in ipairs(segs) do
                local cond, spell = seg:match("^(%[mod:%a+%])%s*(.+)$")
                if not (k < #segs and cond and spell == last) then keep[#keep + 1] = seg end
            end
            out[i] = cmd .. " " .. table.concat(keep, "; ")
        end
    end
    -- nothing castable left = no macro
    local castable = false
    for _, l in ipairs(out) do if l:find("^/cast") then castable = true end end
    if not castable then return nil end
    -- "#showtooltip Spell" whose spell got dropped -> plain #showtooltip
    for i, l in ipairs(out) do if l:find("^#showtooltip") and l:find("{") then out[i] = "#showtooltip" end end
    return table.concat(out, "\n")
end
ns.RotationFill = Fill

local function MacroName(m) return ("U " .. m.name):sub(1, 16) end

local function SaveMacro(m, body, quiet)
    if InCombatLockdown() then if not quiet then ns.P("can't change macros in combat - try again after the fight.") end return end
    if not body then return end
    if #body > 255 then ns.P(("'%s' is too long for a macro (%d/255)."):format(m.name, #body)) return end
    local name = MacroName(m)
    local idx = GetMacroIndexByName(name)
    local ok, err
    if idx and idx > 0 then
        local _, _, old = GetMacroInfo(idx)
        if old == body then return idx end
        ok, err = pcall(EditMacro, idx, name, "INV_MISC_QUESTIONMARK", body)
        if ok and not quiet then ns.P("updated macro '" .. name .. "'.") end
    else
        ok, err = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
        if ok and not quiet then ns.P("made macro '" .. name .. "' (character macros).") end
    end
    if not ok then ns.P("couldn't save the macro - your character macro slots may be full. (" .. tostring(err) .. ")") return end
    return GetMacroIndexByName(name)
end

-- rewrite any of our macros you already made (after learning spells, changing spec, swapping weapons)
local function RefreshMacros()
    if not (db and db.rotation.autoUpdate and DATA) or InCombatLockdown() then return end
    local spec = ActiveSpec()
    local list = DATA.macros[spec]
    if not list then return end
    local snap = Snapshot()
    for _, m in ipairs(list) do
        local idx = GetMacroIndexByName(MacroName(m))
        if idx and idx > 0 then SaveMacro(m, Fill(snap, m.body, false), true) end
    end
end

---------------------------------------------------------------------------
-- Window (same look as the other UglyUI windows: dark panel, theme-colored edge and buttons)
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIRotation", UIParent)
W:SetSize(720, 560)
W:SetPoint("CENTER", 230, 30)   -- leaves room for WoW's macro window on the left
W:SetFrameStrata("HIGH")
W:SetToplevel(true)
W:SetMovable(true)
W:SetClampedToScreen(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", W.StopMovingOrSizing)
W:Hide()
tinsert(UISpecialFrames, "UglyUIRotation")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)

local themed = {}   -- buttons recolored with the theme: { button, selected = fn }
local function Btn(parent, w, h, text, onClick, selected)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    b.SetText = function(self, v) self.t:SetText(v) end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnable", function(self) self.t:SetTextColor(1, 1, 1) end)
    b:SetScript("OnDisable", function(self) self.t:SetTextColor(0.45, 0.45, 0.45) end)
    themed[#themed + 1] = { b = b, sel = selected }
    return b
end

local function Paint()
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    for _, e in ipairs(themed) do
        local k = (e.sel and e.sel()) and 0.55 or 0.22
        e.b.bg:SetColorTexture(r * k, g * k, b * k, 1)
    end
end

local title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 14, -12)
local sub = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)

local Refresh
local close = Btn(W, 22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -8, -8)

local specBtn = Btn(W, 170, 22, "Spec", function(_, mouse)
    local list = { "Auto" }
    for _, s in ipairs(SpecList()) do list[#list + 1] = s end
    local cur, idx = db.rotation.spec, 1
    for i, s in ipairs(list) do if s == cur then idx = i end end
    db.rotation.spec = list[(idx - 1 + (mouse == "RightButton" and -1 or 1)) % #list + 1]
    db.rotation.situation = nil
    Refresh()
    RefreshMacros()
end)
specBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
specBtn:SetPoint("RIGHT", close, "LEFT", -8, 0)

local curSit
local sitBtns = {}
for i = 1, 3 do
    local b = Btn(W, 150, 22, "", function(self) db.rotation.situation = self.key Refresh() end,
        function() return sitBtns[i] and sitBtns[i].key == curSit end)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * 156, -54)
    sitBtns[i] = b
end

-- divider between the columns
local divider = W:CreateTexture(nil, "ARTWORK")
divider:SetColorTexture(1, 1, 1, 0.08)
divider:SetPoint("TOPLEFT", 402, -88)
divider:SetSize(1, 430)

-- left column: what to press
local listHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
listHead:SetPoint("TOPLEFT", 14, -90)
listHead:SetText("What to press, best first")
local list = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
list:SetPoint("TOPLEFT", 14, -112)
list:SetWidth(376)
list:SetJustifyH("LEFT")
list:SetSpacing(3)
local legend = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
legend:SetPoint("BOTTOMLEFT", 14, 36)
legend:SetText("|cff55ff55Green|r = you have it   |cffffd200Yellow|r = train it   |cff777777Grey|r = later level or talent")
local trainLine = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trainLine:SetPoint("BOTTOMLEFT", 14, 14)
trainLine:SetWidth(380)
trainLine:SetJustifyH("LEFT")

-- right column: macros
local RX = 416
local macroHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
macroHead:SetPoint("TOPLEFT", RX, -90)
macroHead:SetText("Your macros")
local previewFor   -- the macro shown in the preview box
local rows = {}
for i = 1, 4 do
    local r = CreateFrame("Frame", nil, W)
    r:SetSize(292, 62)
    r:SetPoint("TOPLEFT", RX, -110 - (i - 1) * 66)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.name:SetPoint("TOPLEFT")
    r.desc = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.desc:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.desc:SetWidth(292)
    r.desc:SetJustifyH("LEFT")
    r.desc:SetMaxLines(2)
    r.make = Btn(r, 90, 18, "Make", function(self) local m = self:GetParent().m
        if m then SaveMacro(m, Fill(Snapshot(), m.body, false)) previewFor = m Refresh() end end)
    r.make:SetPoint("BOTTOMLEFT", 0, 0)
    r.place = Btn(r, 90, 18, "Pick up", function(self) local m = self:GetParent().m
        if not m or InCombatLockdown() then return end
        local idx = SaveMacro(m, Fill(Snapshot(), m.body, false), true)
        if idx then PickupMacro(idx) end
        Refresh()
    end)
    r.place:SetPoint("LEFT", r.make, "RIGHT", 6, 0)
    r.show = Btn(r, 90, 18, "Show", function(self) previewFor = self:GetParent().m Refresh() end,
        function() return rows[i] and rows[i].m ~= nil and rows[i].m == previewFor end)
    r.show:SetPoint("LEFT", r.place, "RIGHT", 6, 0)
    r:Hide()
    rows[i] = r
end

-- preview box: the macro's text right here (now, and after training when it changes)
local box = CreateFrame("Frame", nil, W)
box:SetPoint("TOPLEFT", RX, -378)
box:SetSize(292, 132)
box.bg = box:CreateTexture(nil, "BACKGROUND")
box.bg:SetAllPoints()
box.bg:SetColorTexture(0, 0, 0, 0.45)
box.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
box.text:SetPoint("TOPLEFT", 6, -6)
box.text:SetPoint("BOTTOMRIGHT", -6, 6)
box.text:SetJustifyH("LEFT")
box.text:SetJustifyV("TOP")
box.text:SetSpacing(2)

-- options
local function Check(label, key, x, y)
    local cb = CreateFrame("CheckButton", nil, W)
    cb:SetSize(14, 14)
    cb:SetPoint("BOTTOMLEFT", x, y)
    cb.bg = cb:CreateTexture(nil, "BACKGROUND")
    cb.bg:SetAllPoints()
    cb.bg:SetColorTexture(0, 0, 0, 0.6)
    local mark = cb:CreateTexture(nil, "ARTWORK")
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetPoint("TOPLEFT", -3, 3)
    mark:SetPoint("BOTTOMRIGHT", 3, -3)
    cb:SetCheckedTexture(mark)
    cb.t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.t:SetPoint("LEFT", cb, "RIGHT", 5, 0)
    cb.t:SetText(label)
    cb:SetHitRectInsets(0, -170, -2, -2)
    cb:SetScript("OnClick", function(self) db.rotation[key] = self:GetChecked() and true or false
        if key == "autoUpdate" then RefreshMacros() end end)
    cb.key = key
    return cb
end
local autoCB = Check("Keep my macros up to date", "autoUpdate", RX, 30)
local openCB = Check("Open WoW's macro window with this", "openMacros", RX, 12)

local COLORS = { known = "|cff55ff55", train = "|cffffd200", later = "|cff777777", dagger = "|cffff7777" }

local function Money(c)
    c = math.floor(c or 0)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or (g .. "g") end
    if s > 0 then return cp > 0 and ("%ds %dc"):format(s, cp) or (s .. "s") end
    return cp .. "c"
end

local function Preview(snap)
    local m = previewFor
    if not m then
        box.text:SetText("|cff888888Click Show on a macro to see it here. Make saves it as a character macro, "
            .. "Pick up puts it on your cursor so you can drop it on any bar.|r")
        return
    end
    local now, after = Fill(snap, m.body, false), Fill(snap, m.body, true)
    local t = ("|cffffd200%s|r\n%s"):format(MacroName(m), now or "|cff888888(nothing you know fits it yet)|r")
    if after and after ~= now then t = t .. "\n\n|cffffd200After training:|r\n" .. after end
    box.text:SetText(t)
end

function Refresh()
    if not W:IsShown() then return end
    db = ns.GetDB()
    autoCB:SetChecked(db.rotation.autoUpdate)
    openCB:SetChecked(db.rotation.openMacros)
    if not DATA then
        title:SetText("Rotation helper")
        sub:SetText("")
        list:SetText("Rotations for your class are on the way - Shaman and Rogue are in so far.")
        for _, row in ipairs(rows) do row:Hide() end
        for _, bt in ipairs(sitBtns) do bt:Hide() end
        specBtn:Hide()
        trainLine:SetText("")
        box:Hide()
        Paint()
        return
    end
    local spec, why = ActiveSpec()
    local sits = DATA.specs[spec]
    local snap = Snapshot()
    title:SetText(("Rotation: |cffffd200%s|r"):format(spec))
    sub:SetText(("Level %d %s - spec %s"):format(snap.level, UnitClass("player"), why))
    specBtn:SetText("Spec: " .. (db.rotation.spec or "Auto") .. "  (click to change)")
    local sit
    for _, s in ipairs(sits) do if s.key == db.rotation.situation then sit = s end end
    sit = sit or sits[1]
    curSit = sit.key
    for i, bt in ipairs(sitBtns) do
        local s = sits[i]
        bt:SetShown(s ~= nil)
        if s then bt.key = s.key bt:SetText(s.name) end
    end
    -- the priority list: now, and what changes after training
    local lines = {}
    for n, step in ipairs(sit.steps) do
        local alts = type(step[1]) == "table" and step[1] or { step[1] }
        local nowS = Pick(snap, alts, false)
        local afterS = Pick(snap, alts, true)
        local show = nowS or afterS or alts[1]
        local st, extra = Status(snap, show)
        local tag = ""
        if not nowS then
            if st == "train" then tag = " |cffffd200(train it: " .. Money(extra) .. ")|r"
            elseif st == "dagger" then tag = " |cffff7777(needs a dagger)|r"
            else tag = " |cff777777(" .. (extra or (step.talent and "talent" or "not learned yet")) .. ")|r" end
        end
        local upgrade = ""
        if nowS and afterS and afterS ~= nowS then
            upgrade = (" |cffffd200-> %s after training (%s)|r"):format(afterS, Money(snap.train[afterS] and snap.train[afterS].cost))
        end
        lines[#lines + 1] = ("%d. %s%s|r%s%s\n     |cffaaaaaa%s|r"):format(n, COLORS[st] or "", show, tag, upgrade, step[2])
    end
    list:SetText(table.concat(lines, "\n"))
    if snap.scanned then
        trainLine:SetText(snap.count > 0
            and ("|cffffd200Your trainer has %d thing%s for you (%s).|r"):format(snap.count, snap.count == 1 and "" or "s", Money(snap.cost))
            or "|cff55ff55You're all trained up.|r")
    else
        trainLine:SetText("Open your class trainer once to see what's waiting there and what it costs.")
    end
    -- macros
    local macros = DATA.macros[spec] or {}
    local inList = false
    for i, row in ipairs(rows) do
        local m = macros[i]
        row.m = m
        row:SetShown(m ~= nil)
        if m then
            if m == previewFor then inList = true end
            local body = Fill(snap, m.body, false)
            local idx = GetMacroIndexByName(MacroName(m))
            local have = idx and idx > 0
            row.name:SetText(MacroName(m) .. (have and "  |cff55ff55made|r" or ""))
            row.desc:SetText(m.desc .. (body and "" or "  |cff777777Nothing you know fits it yet.|r"))
            row.make:SetText(have and "Update" or "Make")
            row.make:SetEnabled(body ~= nil)
            row.place:SetEnabled(body ~= nil)
        end
    end
    if not inList then previewFor = nil end
    box:Show()
    Preview(snap)
    Paint()
end

-- WoW's own macro window, opened beside this one on your character macros
local openedMacroUI = false
local function OpenMacroUI()
    if InCombatLockdown() or not db.rotation.openMacros then return end
    if not MacroFrame then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "Blizzard_MacroUI") end
    end
    if not MacroFrame or MacroFrame:IsShown() then return end
    if ShowUIPanel then pcall(ShowUIPanel, MacroFrame) else MacroFrame:Show() end
    openedMacroUI = MacroFrame:IsShown()
    -- the character macros tab (that's where ours are saved)
    pcall(function()
        if MacroFrame.ChangeTab then MacroFrame:ChangeTab(2)
        elseif MacroFrameTab2 and MacroFrameTab2.Click then MacroFrameTab2:Click() end
    end)
end

W:SetScript("OnShow", function()
    db = ns.GetDB()
    Refresh()
    OpenMacroUI()
end)
W:SetScript("OnHide", function()
    if openedMacroUI and MacroFrame and MacroFrame:IsShown() and not InCombatLockdown() then
        if HideUIPanel then pcall(HideUIPanel, MacroFrame) else MacroFrame:Hide() end
    end
    openedMacroUI = false
end)

function ns.ShowRotation()
    if W:IsShown() then W:Hide() else W:Show() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local pending
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        if InCombatLockdown() then return end
        ns.Guard("Rotation", RefreshMacros)
        ns.Guard("Rotation", Refresh)
    end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED",
                     "PLAYER_REGEN_ENABLED", "TRAINER_CLOSED", "PLAYER_LEVEL_UP" }) do pcall(ev.RegisterEvent, ev, e) end
ns.RegUnit(ev, "UNIT_INVENTORY_CHANGED", "player")   -- swapping to / from a dagger
ev:SetScript("OnEvent", function()
    if db then Soon() end
end)

function M.apply()
    db = ns.GetDB()
    Refresh()
end

SLASH_UGLYUIROTATION1 = "/urot"
SLASH_UGLYUIROTATION2 = "/rotation"
SlashCmdList.UGLYUIROTATION = function() ns.ShowRotation() end
