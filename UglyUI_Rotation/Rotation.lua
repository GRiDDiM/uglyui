-- UglyUI - Rotation helper
-- Looks at your class, spec, level, the spells you know and what your trainer has waiting, then:
--   * shows what to press in each situation (solo, group, lots of enemies...), best first
--   * shows how it changes once you've trained what's available (and what that costs)
--   * writes the macros for it, and keeps them up to date as you learn new spells
-- Trainer prices come from the Gold farming module, which notes them whenever you open your class trainer.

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
        plainMacros = nil,    -- macros without Shift / Ctrl / Alt (nil: on when your bars use those keys themselves)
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

-- trainer list noted by the Gold farming module: { [name] = { level, cost, now } } for spells you don't know yet,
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
            local name = (ns.ROTATION_SPECNAMES or {})[tr.name] or tr.name
            if DATA.specs[name] and tr.spent > most then best, most = name, tr.spent end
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

-- Bars that live on the mouse wheel or a controller already use Shift / Ctrl / Alt, so "[mod:shift]" in a macro
-- can't be reached there. Plain macros leave those halves out; the spells get their own buttons instead.
local function PlainOn()
    local v = db and db.rotation.plainMacros
    if v == nil then return db and (db.showMouse or db.showPad) and true or false end
    return v
end
local function PlainBody(body)
    local out = {}
    for line in (body .. "\n"):gmatch("(.-)\n") do
        local cmd, args = line:match("^(/cast)%s+(.*)$")
        if cmd and args:find("[mod", 1, true) then
            local keep = {}
            for seg in args:gmatch("[^;]+") do
                seg = strtrim(seg)
                if not seg:find("^%[[^%]]*mod") then keep[#keep + 1] = seg end
            end
            line = #keep > 0 and (cmd .. " " .. table.concat(keep, "; ")) or nil
        end
        if line then out[#out + 1] = line end
    end
    return table.concat(out, "\n")
end
local function Body(m) return PlainOn() and PlainBody(m.body) or m.body end
local function Desc(m)
    if not PlainOn() then return m.desc end
    return strtrim((m.desc:gsub("%s*%(Shift = [^%)]*%)", ""):gsub("%s*Shift = [^%.]*%.", "")))
end
-- the spells the plain version of a macro leaves out: { "Flame Shock", ... }
local function LeftOut(snap, macros)
    local seen, out = {}, {}
    for _, m in ipairs(macros or {}) do
        if m.only ~= "mods" then
            for alts in m.body:gmatch("%[[^%]]*mod[^%]]*%]%s*{(.-)}") do
                local names = {}
                for a in alts:gmatch("[^|]+") do names[#names + 1] = a:match("^(.-)%(") or a end
                local s = Pick(snap, names, false)
                if s and not seen[s] then seen[s] = true out[#out + 1] = s end
            end
        end
    end
    return out
end
-- the macros on offer for a spec, for the way you play
local function MacroList(spec)
    local out, plain = {}, PlainOn()
    for _, m in ipairs(DATA.macros[spec] or {}) do
        if not m.only or (m.only == "plain") == plain then out[#out + 1] = m end
    end
    return out
end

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
local function RefreshMacros(force)
    if not (db and (db.rotation.autoUpdate or force) and DATA) or InCombatLockdown() then return end
    local spec = ActiveSpec()
    local list = MacroList(spec)
    local snap = Snapshot()
    for _, m in ipairs(list) do
        local idx = GetMacroIndexByName(MacroName(m))
        if idx and idx > 0 then SaveMacro(m, Fill(snap, Body(m), false), true) end
    end
end

---------------------------------------------------------------------------
-- Window (same look as the other UglyUI windows: dark panel, theme-colored edge and buttons)
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIRotation", UIParent)
W:SetSize(720, 610)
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
divider:SetSize(1, 480)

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

local barBtn = Btn(W, 210, 22, "Put this rotation on my bars...")
barBtn:SetPoint("BOTTOMLEFT", 14, 58)
local undoBtn = Btn(W, 90, 22, "Undo that")
undoBtn:SetPoint("LEFT", barBtn, "RIGHT", 6, 0)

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
        if m then SaveMacro(m, Fill(Snapshot(), Body(m), false)) previewFor = m Refresh() end end)
    r.make:SetPoint("BOTTOMLEFT", 0, 0)
    r.place = Btn(r, 90, 18, "Pick up", function(self) local m = self:GetParent().m
        if not m or InCombatLockdown() then return end
        local idx = SaveMacro(m, Fill(Snapshot(), Body(m), false), true)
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
box:SetSize(292, 156)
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
        if key == "autoUpdate" then RefreshMacros() end
        if key == "plainMacros" then RefreshMacros(true) Refresh() end end)
    cb.key = key
    return cb
end
local plainCB = Check("No Shift / Ctrl / Alt in my macros", "plainMacros", RX, 48)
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
            .. "Pick up puts it on your cursor so you can drop it on any bar.|r"
            .. ((PlainOn() and curSit) and (function()
                local left = LeftOut(snap, DATA.macros[(ActiveSpec())])
                return #left > 0 and ("\n\n|cffffd200Give these their own button|r (they were on Shift): " .. table.concat(left, ", ") .. ".") or ""
            end)() or ""))
        return
    end
    local now, after = Fill(snap, Body(m), false), Fill(snap, Body(m), true)
    local t = ("|cffffd200%s|r\n%s"):format(MacroName(m), now or "|cff888888(nothing you know fits it yet)|r")
    if after and after ~= now then t = t .. "\n\n|cffffd200After training:|r\n" .. after end
    box.text:SetText(t)
end

function Refresh()
    if not W:IsShown() then return end
    db = ns.GetDB()
    autoCB:SetChecked(db.rotation.autoUpdate)
    openCB:SetChecked(db.rotation.openMacros)
    plainCB:SetChecked(PlainOn())
    if not DATA then
        title:SetText("Rotation helper")
        sub:SetText("")
        list:SetText("No rotation for your class yet.")
        for _, row in ipairs(rows) do row:Hide() end
        for _, bt in ipairs(sitBtns) do bt:Hide() end
        specBtn:Hide()
        barBtn:Hide() undoBtn:Hide()
        trainLine:SetText("")
        box:Hide()
        Paint()
        return
    end
    undoBtn:SetShown(db.rotation.undo ~= nil)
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
    local lines, buffs, n = {}, {}, 0
    for _, step in ipairs(sit.steps) do
        if step.buff then
            local alts = type(step[1]) == "table" and step[1] or { step[1] }
            local s = Pick(snap, alts, false)
            buffs[#buffs + 1] = s and (COLORS.known .. s .. "|r") or (COLORS.later .. (Pick(snap, alts, true) or alts[1]) .. "|r")
        end
    end
    if #buffs > 0 then lines[1] = "|cffffd200Always on:|r " .. table.concat(buffs, ", ") .. "\n" end
    for _, step in ipairs(sit.steps) do if not step.buff then
        n = n + 1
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
    end end
    list:SetText(table.concat(lines, "\n"))
    if snap.scanned then
        trainLine:SetText(snap.count > 0
            and ("|cffffd200Your trainer has %d thing%s for you (%s).|r"):format(snap.count, snap.count == 1 and "" or "s", Money(snap.cost))
            or "|cff55ff55You're all trained up.|r")
    else
        trainLine:SetText("Open your class trainer once to see what's waiting there and what it costs.")
    end
    -- macros
    local macros = MacroList(spec)
    local inList = false
    for i, row in ipairs(rows) do
        local m = macros[i]
        row.m = m
        row:SetShown(m ~= nil)
        if m then
            if m == previewFor then inList = true end
            local body = Fill(snap, Body(m), false)
            local idx = GetMacroIndexByName(MacroName(m))
            local have = idx and idx > 0
            row.name:SetText(MacroName(m) .. (have and "  |cff55ff55made|r" or ""))
            row.desc:SetText(Desc(m) .. (body and "" or "  |cff777777Nothing you know fits it yet.|r"))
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

---------------------------------------------------------------------------
-- Put the rotation on your bars: the spells of the rotation, best first, on the buttons you play with (mouse,
-- controller, touch or standard bar). Shows the plan first, moves what was there to free buttons, and can undo.
---------------------------------------------------------------------------
local plan          -- the plan on screen
local PlanWin
do
    local function Name(id) return ns.FillSpellName and ns.FillSpellName(id) end
    -- the buttons of the control scheme in use, easiest to reach first: { { slot =, label = }, ... }, scheme name
    local function Buttons()
        local out = {}
        local function add(slot, label) out[#out + 1] = { slot = slot, label = label } end
        local function Pad()
            local set = db.set or 1
            for page = 1, 4 do
                local on = page == 1 or (page == 2 and db.padLayers.lt) or (page == 3 and db.padLayers.rt) or (page == 4 and db.padLayers.both)
                if on then
                    for _, i in ipairs({ 7, 5, 6, 1, 2, 3, 4 }) do      -- X Y B, then the D-pad (A stays jump)
                        add(ns.PadSlot(set, page, i), ns.PAGE_NAMES[page] .. ns.PAD_LAYOUT[i].name)
                    end
                end
            end
            return out, "controller bar"
        end
        if db.showPad and ns.PadSlot and (not db.showMouse or (ns.GamepadOn and ns.GamepadOn())) then return Pad() end
        if db.showMouse then
            for _, base in ipairs({ 0, 3, 6, 9 }) do                    -- wheel up, wheel down, then the click
                for _, j in ipairs({ 1, 3, 2 }) do
                    local info, key = ns.MOUSE_LAYOUT[base + j], db.mouseKeys[base + j]
                    if info and db.mouseSets[info.col] and key and key ~= "" then add((db.mouseStart or 109) + base + j - 1, info.name) end
                end
            end
            if #out > 0 then return out, "mouse bar" end
        end
        if db.showPad and ns.PadSlot then return Pad() end
        if db.touch and db.touch.show and ns.TouchSlot then
            for i = 1, math.min(10, db.touch.perSide or 6) do
                add(ns.TouchSlot(10 + i), "Right " .. i)
                add(ns.TouchSlot(i), "Left " .. i)
            end
            return out, "touch buttons"
        end
        -- standard bars (ours or the game's): the main bar, on the page your stance shows
        local off = GetBonusBarOffset and tonumber((ns.Known(GetBonusBarOffset()))) or 0
        local start = off > 0 and (6 + off - 1) * 12 or 0
        for i = 1, 12 do add(start + i, "Main bar " .. i) end
        return out, off > 0 and "main bar (the stance or form you're in now)" or "main bar"
    end

    -- the rotation's spells you know: this tab's first, then the other tabs'
    local function Wanted(max)
        local spec = ActiveSpec()
        local snap, seen, out = Snapshot(), {}, {}
        local function take(sit)
            for _, step in ipairs(sit.steps) do
                if not step.buff and step.bar ~= false and #out < max then
                    local s = Pick(snap, type(step[1]) == "table" and step[1] or { step[1] }, false)
                    if s and not seen[s] then seen[s] = true out[#out + 1] = s end
                end
            end
        end
        for _, sit in ipairs(DATA.specs[spec]) do if sit.key == curSit then take(sit) end end
        for _, sit in ipairs(DATA.specs[spec]) do if sit.key ~= curSit then take(sit) end end
        return out
    end

    -- what's on a button: { kind, name, id, index } (nil = empty). back = we can put it back from scratch
    local function On(slot)
        if not HasAction(slot) then return nil end
        local kind, id = GetActionInfo(slot)
        local e = { kind = kind or "?", id = id }
        if kind == "spell" then e.name = Name(id) e.back = e.name ~= nil
        elseif kind == "macro" then
            e.name = GetActionText and GetActionText(slot)
            local idx = e.name and e.name ~= "" and GetMacroIndexByName(e.name)
            e.index = idx and idx > 0 and idx or nil
            e.back = e.index ~= nil
        elseif kind == "item" then
            e.name = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(id)
            e.back = true
        end
        e.name = e.name or kind or "something"
        return e
    end
    local function Hold(e)      -- get a copy of it on the cursor
        ClearCursor()
        if e.kind == "spell" then
            local _, book = ns.FillSpellbook()
            if book[e.name] then return ns.FillPickup(book[e.name]) end
            if C_Spell and C_Spell.PickupSpell and e.id then pcall(C_Spell.PickupSpell, e.id) end
        elseif e.kind == "macro" then
            local idx = GetMacroIndexByName(e.name)
            if idx and idx > 0 then PickupMacro(idx) end
        elseif e.kind == "item" then
            local f = (C_Item and C_Item.PickupItem) or PickupItem
            pcall(f, e.id)
        end
        return GetCursorInfo() ~= nil
    end
    local function Same(a, b) return a and b and a.kind == b.kind and a.name == b.name end

    -- mode "all": arrange them best first. mode "add": leave everything, use free buttons only.
    local function MakePlan(mode)
        local all, scheme = Buttons()
        local btns, now, mine, stay = {}, {}, {}, {}
        for _, b in ipairs(all) do      -- mounts, pets, flyouts and the like can't be put back by an undo: they stay put
            local e = On(b.slot)
            if mode == "add" or not e or e.back then btns[#btns + 1] = b else stay[#stay + 1] = b.label end
        end
        for _, b in ipairs(btns) do now[b.slot] = On(b.slot) or false mine[b.slot] = true end
        local p = { mode = mode, scheme = scheme, put = {}, move = {}, gone = {}, left = {}, stay = stay }
        local want = Wanted(#btns)
        p.want = want
        local wanted = {}
        for _, s in ipairs(want) do wanted[s] = true end
        if mode == "add" then
            local have = {}
            for _, b in ipairs(btns) do local e = now[b.slot] if e and e.kind == "spell" then have[e.name] = true end end
            local k = 1
            for _, s in ipairs(want) do
                if not have[s] then
                    while btns[k] and now[btns[k].slot] do k = k + 1 end
                    if btns[k] then p.put[#p.put + 1] = { slot = btns[k].slot, label = btns[k].label, spell = s } k = k + 1
                    else p.left[#p.left + 1] = s end
                end
            end
            return p
        end
        -- free buttons for what has to move: other bars you can see, then this one's leftovers
        local free = {}
        for _, slot in ipairs(ns.FillSlots and ns.FillSlots() or {}) do
            if not mine[slot] and not HasAction(slot) then free[#free + 1] = slot end
        end
        local seen = {}
        for _, slot in ipairs(ns.FillSlots and ns.FillSlots() or {}) do seen[#seen + 1] = slot end
        for _, b in ipairs(btns) do seen[#seen + 1] = b.slot end
        local function Elsewhere(e, taken)      -- already on another button you can see, so nothing is lost
            for _, s in ipairs(seen) do
                if not taken[s] and Same(On(s), e) then return true end
            end
        end
        local targets = {}
        for i = 1, #want do targets[btns[i].slot] = true end
        -- buttons of this scheme that held a rotation spell which now sits elsewhere, and empty ones
        for i = #want + 1, #btns do
            local e = now[btns[i].slot]
            if not e then table.insert(free, 1, btns[i].slot)
            elseif e.kind == "spell" and wanted[e.name] then
                table.insert(free, 1, btns[i].slot)
                p.clear = p.clear or {}
                p.clear[btns[i].slot] = true
            end
        end
        local k, f = 1, 1
        for _, s in ipairs(want) do
            if btns[k] then
                local e = now[btns[k].slot]
                if e and not (e.kind == "spell" and wanted[e.name]) and not Elsewhere(e, targets) then
                    if free[f] then
                        p.move[#p.move + 1] = { from = btns[k].slot, to = free[f], what = e.name }
                        f = f + 1
                    else p.gone[#p.gone + 1] = e.name end
                end
                p.put[#p.put + 1] = { slot = btns[k].slot, label = btns[k].label, spell = s,
                                      same = now[btns[k].slot] and now[btns[k].slot].kind == "spell" and now[btns[k].slot].name == s }
                k = k + 1
            else p.left[#p.left + 1] = s end
        end
        return p
    end

    local function DoPlan(p)
        if InCombatLockdown() then ns.P("can't change your bars in combat - try again after the fight.") return end
        local undo = { slots = {} }
        local function Remember(slot) if undo.slots[slot] == nil then undo.slots[slot] = On(slot) or false end end
        for _, m in ipairs(p.move) do Remember(m.from) Remember(m.to) end
        for _, x in ipairs(p.put) do Remember(x.slot) end
        for slot in pairs(p.clear or {}) do Remember(slot) end
        for slot in pairs(p.clear or {}) do PickupAction(slot) ClearCursor() end
        undo.moves = {}
        for _, m in ipairs(p.move) do
            ClearCursor()
            PickupAction(m.from)
            PlaceAction(m.to)
            ClearCursor()
            undo.moves[#undo.moves + 1] = { from = m.from, to = m.to }
        end
        local done, failed = 0, {}
        for _, x in ipairs(p.put) do
            if not x.same then
                if Hold({ kind = "spell", name = x.spell }) then
                    PlaceAction(x.slot)
                    ClearCursor()
                    done = done + 1
                else failed[#failed + 1] = x.spell end
            end
        end
        ClearCursor()
        undo.after = {}
        for slot in pairs(undo.slots) do undo.after[slot] = On(slot) or false end
        db.rotation.undo = undo
        ns.P(("rotation on your %s: %d button%s set.%s%s"):format(p.scheme, done, done == 1 and "" or "s",
            #p.move > 0 and (" Moved %d other thing%s to free buttons."):format(#p.move, #p.move == 1 and "" or "s") or "",
            " Changed your mind? Undo is in the rotation window (/urot)."))
        if #failed > 0 then ns.P("couldn't pick up: " .. table.concat(failed, ", ") .. ".") end
    end

    function ns.RotationUndo()
        local u = db and db.rotation.undo
        if not u then ns.P("nothing to undo.") return end
        if InCombatLockdown() then ns.P("can't change your bars in combat - try again after the fight.") return end
        -- buttons you changed yourself since then are left alone
        local function Mine(slot) local a, b = u.after[slot], On(slot) return (not a and not b) or Same(a, b) end
        local ok = {}
        for slot in pairs(u.slots) do ok[slot] = Mine(slot) end
        local back = {}
        for i = #u.moves, 1, -1 do
            local m = u.moves[i]
            if ok[m.from] and ok[m.to] then
                ClearCursor()
                PickupAction(m.to)
                PlaceAction(m.from)      -- (what was on it lands on the cursor and is dropped)
                ClearCursor()
                back[m.from] = true
            end
        end
        for slot, e in pairs(u.slots) do
            if ok[slot] and not back[slot] then
                if e then if not Same(On(slot), e) and Hold(e) then PlaceAction(slot) ClearCursor() end
                elseif HasAction(slot) then PickupAction(slot) ClearCursor() end
            end
        end
        ClearCursor()
        db.rotation.undo = nil
        ns.P("put your buttons back the way they were.")
    end

    -- the plan, over the left column
    PlanWin = CreateFrame("Frame", nil, W)
    PlanWin:SetPoint("TOPLEFT", 4, -84)
    PlanWin:SetPoint("BOTTOMRIGHT", W, "BOTTOMLEFT", 400, 6)
    PlanWin:SetFrameLevel(W:GetFrameLevel() + 20)
    PlanWin:EnableMouse(true)
    PlanWin.bg = PlanWin:CreateTexture(nil, "BACKGROUND")
    PlanWin.bg:SetAllPoints()
    PlanWin.bg:SetColorTexture(0.05, 0.05, 0.075, 1)
    PlanWin.text = PlanWin:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    PlanWin.text:SetPoint("TOPLEFT", 10, -8)
    PlanWin.text:SetWidth(376)
    PlanWin.text:SetJustifyH("LEFT")
    PlanWin.text:SetSpacing(3)
    PlanWin:Hide()
    local go, all, add, no
    function ns.RotationPlan(mode)
        if not DATA then return end
        if not (ns.FillSpellbook and ns.FillPickup) then return end
        plan = MakePlan(mode)
        local t = { ("|cffffd200%s|r on your |cffffd200%s|r"):format(mode == "all" and "Best first" or "Only what's missing", plan.scheme), "" }
        for _, x in ipairs(plan.put) do
            t[#t + 1] = ("%s:  |cff55ff55%s|r%s"):format(x.label, x.spell, x.same and " |cff777777(already there)|r" or "")
        end
        if #plan.put == 0 then t[#t + 1] = #plan.left > 0 and "No free buttons there. Try Best first, or free one up." or "It's all on there already." end
        local small = {}
        if #plan.move > 0 then
            local n = {}
            for i = 1, math.min(5, #plan.move) do n[i] = plan.move[i].what end
            small[#small + 1] = "Moves to free buttons: " .. table.concat(n, ", ") .. (#plan.move > 5 and (" and %d more"):format(#plan.move - 5) or "") .. "."
        end
        if #plan.gone > 0 then small[#small + 1] = "|cffff9966Comes off your bars (no free buttons left): " .. table.concat(plan.gone, ", ") .. ".|r" end
        if #plan.left > 0 then small[#small + 1] = "Doesn't fit: " .. table.concat(plan.left, ", ") .. "." end
        if #plan.stay > 0 then small[#small + 1] = "Left alone (a mount, pet or similar is on it): " .. table.concat(plan.stay, ", ") .. "." end
        small[#small + 1] = "Buffs you keep on aren't included. You can undo this."
        t[#t + 1] = ""
        t[#t + 1] = "|cffaaaaaa" .. table.concat(small, "\n") .. "|r"
        PlanWin.text:SetText(table.concat(t, "\n"))
        go:SetEnabled(#plan.put > 0)
        PlanWin:Show()
        Paint()
    end
    go = Btn(PlanWin, 86, 22, "Do it", function() DoPlan(plan) PlanWin:Hide() Refresh() end)
    go:SetPoint("BOTTOMLEFT", 10, 8)
    all = Btn(PlanWin, 86, 22, "Best first", function() ns.RotationPlan("all") end, function() return plan and plan.mode == "all" end)
    all:SetPoint("LEFT", go, "RIGHT", 6, 0)
    add = Btn(PlanWin, 100, 22, "Only missing", function() ns.RotationPlan("add") end, function() return plan and plan.mode == "add" end)
    add:SetPoint("LEFT", all, "RIGHT", 6, 0)
    no = Btn(PlanWin, 76, 22, "Cancel", function() PlanWin:Hide() end)
    no:SetPoint("LEFT", add, "RIGHT", 6, 0)
end
barBtn:SetScript("OnClick", function() ns.RotationPlan("all") end)
undoBtn:SetScript("OnClick", function() ns.RotationUndo() Refresh() end)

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
    PlanWin:Hide()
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
    if W:IsShown() and not (ns.BehindConfig and ns.BehindConfig(W)) then W:Hide() return end
    W:Show()
    if ns.ToFront then ns.ToFront(W) end     -- in front of the settings, when you open it from there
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
SlashCmdList.UGLYUIROTATION = function(msg)
    msg = msg and strtrim(msg):lower() or ""
    if msg == "undo" then db = ns.GetDB() ns.RotationUndo() return end
    ns.ShowRotation()
end
