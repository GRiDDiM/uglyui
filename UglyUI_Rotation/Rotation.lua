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
             dagger = HasDagger(), level = UnitLevel("player") or 1 }
end

-- can you cast it now / after training? and why not
local function Status(snap, spell)
    if ns.ROTATION_DAGGER[spell] and not snap.dagger then
        return snap.known[spell] and "dagger" or "later", "needs a dagger"
    end
    if snap.known[spell] then return "known" end
    local t = snap.train[spell]
    if t and t.now then return "train", t.cost end
    if t then return "later", t.level and ("level " .. t.level) or nil end
    return "later"
end

local function Pick(snap, alts, afterTraining)
    for _, s in ipairs(alts) do
        local st = Status(snap, s)
        if st == "known" or (afterTraining and st == "train") then return s, st end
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
    if not (GetNumTalentTabs and GetTalentTabInfo and DATA) then return end
    local best, most = nil, 0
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
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUIRotation", UIParent)
W:SetSize(660, 470)
W:SetPoint("CENTER", 0, 40)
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
W.bg = W:CreateTexture(nil, "BACKGROUND")
W.bg:SetAllPoints()
W.bg:SetColorTexture(0.04, 0.04, 0.06, 0.96)
W.edge = W:CreateTexture(nil, "BORDER")
W.edge:SetPoint("TOPLEFT", -1, 1)
W.edge:SetPoint("BOTTOMRIGHT", 1, -1)
local close = CreateFrame("Button", nil, W, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

local title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 12, -10)
local sub = W:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)

local function Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local Refresh
local specBtn = Button(W, "Spec", 170, function(_, mouse)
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
specBtn:SetPoint("TOPRIGHT", -36, -12)

local sitBtns = {}
for i = 1, 3 do
    local b = Button(W, "", 150, function(self) db.rotation.situation = self.key Refresh() end)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 156, -50)
    sitBtns[i] = b
end

-- left: the priority list
local list = W:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
list:SetPoint("TOPLEFT", 14, -84)
list:SetWidth(380)
list:SetJustifyH("LEFT")
list:SetSpacing(4)
local trainLine = W:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
trainLine:SetPoint("BOTTOMLEFT", 14, 14)
trainLine:SetWidth(380)
trainLine:SetJustifyH("LEFT")

-- right: macros
local macroHead = W:CreateFontString(nil, "OVERLAY", "GameFontNormal")
macroHead:SetPoint("TOPLEFT", 408, -84)
macroHead:SetText("Your macros")
local rows = {}
for i = 1, 4 do
    local r = CreateFrame("Frame", nil, W)
    r:SetSize(240, 82)
    r:SetPoint("TOPLEFT", 408, -102 - (i - 1) * 88)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.name:SetPoint("TOPLEFT")
    r.desc = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.desc:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.desc:SetWidth(240)
    r.desc:SetJustifyH("LEFT")
    r.make = Button(r, "Make", 76, function(self) local m = self:GetParent().m
        if m then SaveMacro(m, Fill(Snapshot(), m.body, false)) Refresh() end end)
    r.make:SetPoint("BOTTOMLEFT", 0, 0)
    r.place = Button(r, "Pick up", 76, function(self) local m = self:GetParent().m
        if not m or InCombatLockdown() then return end
        local idx = SaveMacro(m, Fill(Snapshot(), m.body, false), true)
        if idx then PickupMacro(idx) end
    end)
    r.place:SetPoint("LEFT", r.make, "RIGHT", 4, 0)
    r.show = Button(r, "Show", 76, function(self) local m = self:GetParent().m
        if m then
            local snap = Snapshot()
            local now, after = Fill(snap, m.body, false), Fill(snap, m.body, true)
            ns.P(("|cffffd200%s|r now:\n%s"):format(MacroName(m), now or "(nothing you know yet)"))
            if after ~= now then ns.P(("after training:\n%s"):format(after or "-")) end
        end end)
    r.show:SetPoint("LEFT", r.place, "RIGHT", 4, 0)
    for _, b in ipairs({ r.make, r.place, r.show }) do b:GetFontString():SetFontObject("GameFontNormalSmall") end
    r:Hide()
    rows[i] = r
end
local autoCB = CreateFrame("CheckButton", nil, W, "UICheckButtonTemplate")
autoCB:SetSize(22, 22)
autoCB:SetPoint("BOTTOMLEFT", 404, 10)
autoCB.text = autoCB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
autoCB.text:SetPoint("LEFT", autoCB, "RIGHT", 2, 0)
autoCB.text:SetText("Keep my macros up to date")
autoCB:SetScript("OnClick", function(self) db.rotation.autoUpdate = self:GetChecked() and true or false RefreshMacros() end)

local COLORS = { known = "|cff55ff55", train = "|cffffd200", later = "|cff777777", dagger = "|cffff7777" }

local function Money(c)
    c = math.floor(c or 0)
    local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or (g .. "g") end
    if s > 0 then return cp > 0 and ("%ds %dc"):format(s, cp) or (s .. "s") end
    return cp .. "c"
end

function Refresh()
    if not W:IsShown() then return end
    db = ns.GetDB()
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.9)
    autoCB:SetChecked(db.rotation.autoUpdate)
    if not DATA then
        title:SetText("Rotation helper")
        sub:SetText("")
        list:SetText("Rotations for your class are on the way - Shaman and Rogue are in so far.")
        for _, row in ipairs(rows) do row:Hide() end
        for _, bt in ipairs(sitBtns) do bt:Hide() end
        specBtn:Hide()
        trainLine:SetText("")
        return
    end
    local spec, why = ActiveSpec()
    local sits = DATA.specs[spec]
    local snap = Snapshot()
    title:SetText(("Rotation: |cffffd200%s|r"):format(spec))
    sub:SetText(("Level %d %s - spec %s"):format(snap.level, UnitClass("player"), why))
    specBtn:SetText("Spec: " .. (db.rotation.spec or "Auto"))
    local sit
    for _, s in ipairs(sits) do if s.key == db.rotation.situation then sit = s end end
    sit = sit or sits[1]
    for i, bt in ipairs(sitBtns) do
        local s = sits[i]
        bt:SetShown(s ~= nil)
        if s then
            bt.key = s.key
            bt:SetText((s == sit and "|cffffffff" or "|cffaaaaaa") .. s.name .. "|r")
        end
    end
    -- the priority list: now, and what changes after training
    local lines, n = {}, 0
    for _, step in ipairs(sit.steps) do
        local alts = type(step[1]) == "table" and step[1] or { step[1] }
        local nowS = Pick(snap, alts, false)
        local afterS, afterSt = Pick(snap, alts, true)
        local show = nowS or afterS or alts[1]
        local st, extra = Status(snap, show)
        n = n + 1
        local tag = ""
        if st == "train" then tag = " |cffffd200(train it: " .. Money(extra) .. ")|r"
        elseif st == "later" then
            tag = " |cff777777(" .. (extra or (step.talent and "talent" or "not learned yet")) .. ")|r"
        elseif st == "dagger" then tag = " |cffff7777(needs a dagger)|r" end
        local upgrade = ""
        if nowS and afterS and afterS ~= nowS then
            upgrade = (" |cffffd200-> %s after training (%s)|r"):format(afterS, Money(snap.train[afterS] and snap.train[afterS].cost))
        end
        lines[#lines + 1] = ("%d. %s%s|r%s%s\n    |cffbbbbbb%s|r"):format(n, COLORS[st] or "", nowS or show, nowS and "" or tag, upgrade, step[2])
    end
    list:SetText(table.concat(lines, "\n"))
    if snap.scanned then
        if snap.count > 0 then
            trainLine:SetText(("|cffffd200Your trainer has %d thing%s for you (%s).|r Yellow = goes in once you train it."):format(
                snap.count, snap.count == 1 and "" or "s", Money(snap.cost)))
        else
            trainLine:SetText("|cff55ff55You're all trained up.|r Grey = later levels or talents.")
        end
    else
        trainLine:SetText("Open your class trainer once and this shows what's waiting there and what it costs (needs the Goals module).")
    end
    -- macros
    local macros = DATA.macros[spec] or {}
    for i, row in ipairs(rows) do
        local m = macros[i]
        row.m = m
        row:SetShown(m ~= nil)
        if m then
            local body = Fill(snap, m.body, false)
            local idx = GetMacroIndexByName(MacroName(m))
            local have = idx and idx > 0
            row.name:SetText(MacroName(m) .. (have and "  |cff55ff55(made)|r" or ""))
            row.desc:SetText(m.desc .. (body and "" or "\n|cff777777Nothing you know fits it yet.|r"))
            row.make:SetText(have and "Update" or "Make")
            row.make:SetEnabled(body ~= nil)
            row.place:SetEnabled(body ~= nil)
        end
    end
end

W:SetScript("OnShow", Refresh)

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
