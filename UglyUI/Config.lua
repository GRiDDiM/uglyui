-- UglyUI - settings window, keybind mode, minimap button

local ADDON, ns = ...
local P = ns.P

---------------------------------------------------------------------------
-- Keybind mode
---------------------------------------------------------------------------
local bindMode = false
local target            -- { kind = "pad"|"mouse"|"setnext"|"setprev", index = n }
local overlays = {}
local hoverOverlay

local MODIFIER_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    UNKNOWN = true, LMETA = true, RMETA = true,
}
local MOUSE_NAMES = {
    LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3",
    Button4 = "BUTTON4", Button5 = "BUTTON5",
}

local function CurrentMods()
    local m = {}
    if IsAltKeyDown() then m[#m + 1] = "ALT" end
    if IsControlKeyDown() then m[#m + 1] = "CTRL" end
    if IsShiftKeyDown() then m[#m + 1] = "SHIFT" end
    return m
end


local function TargetLabel(t)
    if not t then return "" end
    if t.kind == "pad" then return "controller " .. ns.PAD_LAYOUT[t.index].name end
    if t.kind == "mouse" then return "mouse " .. ns.MOUSE_LAYOUT[t.index].name end
    if t.kind == "touch" then return "touch " .. (t.name or t.index) end
    if t.kind == "setnext" then return "Next set" end
    if t.kind == "panic" then return "PANIC button" end
    if t.kind == "wow" then return t.name or t.bind end
    return "Previous set"
end

local function CurrentBinding(t)
    local db = ns.GetDB()
    if t.kind == "pad" then
        local k, pk = db.keys[t.index], db.padKeys[t.index]
        return ("Keyboard: %s   Controller: %s"):format(k ~= "" and k or "-", pk ~= "" and pk or "-")
    elseif t.kind == "mouse" then
        local k = db.mouseKeys[t.index]
        return "Bound to: " .. (k ~= "" and k or "-")
    elseif t.kind == "touch" then
        local k = db.touch.keys[t.index]
        return "Bound to: " .. ((k and k ~= "") and k or "-")
    elseif t.kind == "wow" then
        local keys = { GetBindingKey(t.bind) }
        return "Bound to: " .. (#keys > 0 and table.concat(keys, ", ") or "-")
    end
    return ""
end

local function Dedupe(key, keepList, keepIndex)
    local db = ns.GetDB()
    for _, list in ipairs({ db.keys, db.padKeys, db.mouseKeys, db.touch.keys }) do
        for i, k in pairs(list) do
            if k == key and not (list == keepList and i == keepIndex) then list[i] = "" end
        end
    end
    if db.setNextKey == key and keepList ~= "setnext" then db.setNextKey = "" end
    if db.setPrevKey == key and keepList ~= "setprev" then db.setPrevKey = "" end
    if type(db.panic) == "table" and db.panic.key == key and keepList ~= "panic" then db.panic.key = "" end
end

local function ShowBindTooltip(owner)
    if not owner or not target then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Bind: " .. TargetLabel(target), 1, 0.82, 0)
    GameTooltip:AddLine(CurrentBinding(target), 1, 1, 1)
    GameTooltip:AddLine("Press a key, scroll, or click (middle/4/5) to bind.", 0.7, 0.7, 0.7, true)
    if target.kind == "touch" then
        GameTooltip:AddLine("Touch buttons don't need keys, but you can bind one (modifiers included).", 0.7, 0.7, 0.7, true)
    elseif target.kind == "pad" then
        GameTooltip:AddLine("Modifiers are layers here, so bind the plain key. Controller buttons work too.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine("Right-click to clear.  Esc to finish.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

-- standard bars and sidebars: a real WoW keybind (Options > Keybindings shows it too)
local function SaveWowBindings()
    if SaveBindings then pcall(SaveBindings, (GetCurrentBindingSet and GetCurrentBindingSet()) or 2) end
end
local function ClearWowBinding(cmd)
    for _, k in ipairs({ GetBindingKey(cmd) }) do SetBinding(k) end
end

local function Assign(key, fromGamepad)
    if not target or not key or key == "" then return end
    local db = ns.GetDB()
    local t = target
    if t.kind == "pad" then
        if fromGamepad then
            Dedupe(key, db.padKeys, t.index)
            db.padKeys[t.index] = key
        else
            Dedupe(key, db.keys, t.index)
            db.keys[t.index] = key
            if #CurrentMods() > 0 then
                P("modifiers are your LT/RT layers, so " .. key .. " was bound on its own.")
            end
        end
    elseif t.kind == "wow" then
        local full = ns.Combo(CurrentMods(), key)
        Dedupe(full, "wow", nil)   -- UglyUI's own keys would win over it, so free the key there
        ClearWowBinding(t.bind)    -- one key per button, like the rest of keybind mode
        if not SetBinding(full, t.bind) then P("couldn't bind " .. full .. ".") return end
        SaveWowBindings()
        key = full
    elseif t.kind == "mouse" or t.kind == "touch" then
        local list = (t.kind == "mouse") and db.mouseKeys or db.touch.keys
        local full = ns.Combo(CurrentMods(), key)
        Dedupe(full, list, t.index)
        list[t.index] = full
        key = full
    else
        local full = fromGamepad and key or ns.Combo(CurrentMods(), key)
        Dedupe(full, t.kind, nil)
        if t.kind == "setnext" then db.setNextKey = full
        elseif t.kind == "panic" then ns.Sub("panic").key = full
        else db.setPrevKey = full end
        key = full
    end
    P(("%s bound to %s"):format(TargetLabel(t), key))
    ns.SafeApply()
    if t.kind == "setnext" or t.kind == "setprev" or t.kind == "panic" then
        target = nil
        if not overlays[1] or not overlays[1]:IsShown() then ns.ExitBindMode() end
    else
        ShowBindTooltip(hoverOverlay)
    end
end

local function Clear(t)
    local db = ns.GetDB()
    if t.kind == "pad" then db.keys[t.index] = ""; db.padKeys[t.index] = ""
    elseif t.kind == "mouse" then db.mouseKeys[t.index] = ""
    elseif t.kind == "touch" then db.touch.keys[t.index] = ""
    elseif t.kind == "wow" then ClearWowBinding(t.bind) SaveWowBindings() end
    P(TargetLabel(t) .. " unbound.")
    ns.SafeApply()
end

local capture = CreateFrame("Frame", "UglyUIBindCapture", UIParent)
capture:SetFrameStrata("TOOLTIP")
capture:SetSize(1, 1)
capture:SetPoint("TOP")
capture:EnableKeyboard(true)
capture:Hide()

capture:SetScript("OnKeyDown", function(_, key)
    if MODIFIER_KEYS[key] or key == "PRINTSCREEN" then return end
    if key == "ESCAPE" then ns.ExitBindMode() return end
    Assign(key, false)
end)
if capture.EnableGamePadButton then
    pcall(capture.EnableGamePadButton, capture, true)
    capture:SetScript("OnGamePadButtonDown", function(_, key)
        if key == "PADMENU" or (key == "PADBACK" and not target) then ns.ExitBindMode() return end
        Assign(key, true)
    end)
end

local function MakeOverlay(b)
    local o = CreateFrame("Button", nil, b)
    o:SetAllPoints()
    o:SetFrameLevel(b:GetFrameLevel() + 40)
    o:RegisterForClicks("AnyUp")
    o:EnableMouseWheel(true)
    o.tex = o:CreateTexture(nil, "OVERLAY")
    o.tex:SetAllPoints()
    o.tex:SetColorTexture(0.2, 0.6, 1, 0.3)
    o.t = { kind = b.kind, index = b.index, name = b.info and b.info.name }
    -- standard bars and sidebars bind straight to their WoW action bar keybind
    if b.kind == "std" and b.def and b.def.bind and b.index then
        o.t.kind, o.t.bind = "wow", b.def.bind:format(b.index)
    end
    o.std = (b.kind == "std" and not o.t.bind) or b.kind == "panic"
    o.panic = b.kind == "panic"
    o:SetScript("OnEnter", function(self)
        if self.std then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.panic then
                GameTooltip:AddLine("PANIC bar button", 1, 0.82, 0)
                GameTooltip:AddLine("These are clicked, not keybound. The PANIC button itself can have a key (PANIC Bar tab).", 1, 1, 1, true)
            else
                GameTooltip:AddLine("Standard bar button", 1, 0.82, 0)
                GameTooltip:AddLine("These use your normal WoW keybinds (Options > Keybindings > Action Bars).", 1, 1, 1, true)
            end
            GameTooltip:Show()
            return
        end
        target = self.t; hoverOverlay = self; ShowBindTooltip(self)
    end)
    o:SetScript("OnLeave", function(self)
        if target == self.t then target = nil end
        if hoverOverlay == self then hoverOverlay = nil end
        GameTooltip:Hide()
    end)
    o:SetScript("OnMouseWheel", function(self, delta)
        if self.std then return end
        Assign(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN", false)
    end)
    o:SetScript("OnClick", function(self, btn)
        if self.std then return end
        if btn == "RightButton" and #CurrentMods() == 0 then Clear(self.t) ShowBindTooltip(self) return end
        if btn == "LeftButton" and #CurrentMods() == 0 then return end
        Assign(MOUSE_NAMES[btn] or btn, false)
    end)
    o:Hide()
    return o
end

function ns.EnterBindMode(onlyTarget)
    if InCombatLockdown() then P("can't change bindings in combat.") return end
    bindMode = true
    pcall(capture.SetPropagateKeyboardInput, capture, false)
    capture:Show()
    if onlyTarget then
        target = onlyTarget
        P("press a key for " .. TargetLabel(onlyTarget) .. " (Esc to cancel).")
    else
        for i = #overlays + 1, #ns.allButtons do overlays[i] = MakeOverlay(ns.allButtons[i]) end
        for _, o in ipairs(overlays) do o:Show() end
        P("keybind mode: hover a button and press a key, scroll or click. Esc when done.")
    end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.ExitBindMode()
    if not bindMode then return end
    bindMode = false
    target = nil
    capture:Hide()
    for _, o in ipairs(overlays) do o:Hide() end
    GameTooltip:Hide()
    if ns.RefreshConfig then ns.RefreshConfig() end
end

---------------------------------------------------------------------------
-- Widgets (every one takes a tooltip). Keys can be dotted paths: "touch.scale"
---------------------------------------------------------------------------
local cfg
local widgets = {}
local function DB() return ns.GetDB() end

local function Root(path)
    if path:sub(1, 4) == "seq." then return ns.CurrentSequence().opts, path:sub(5) end
    return DB(), path
end

local function Get(path)
    local t
    t, path = Root(path)
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[tonumber(part) or part]   -- "clicks.3.mod" -> clicks[3].mod
    end
    return t
end

local function Set(path, v)
    local t
    t, path = Root(path)
    local parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = tonumber(part) or part end
    for i = 1, #parts - 1 do t = t[parts[i]] end
    t[parts[#parts]] = v
end

-- settings search: every labelled widget is noted with the page it's on while the pages are built
local building, searchIndex = nil, {}
local function Index(label, text, frame)
    if building and type(label) == "string" and label ~= "" then
        searchIndex[#searchIndex + 1] = { page = building, label = label, text = text or "", frame = frame }
    end
end

local function Tip(frame, title, text)
    Index(title, text, frame)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Themed pieces get recolored with your border color whenever settings change.
local themed = {}
local function Paint(obj, kind)
    themed[#themed + 1] = { obj, kind }
    return obj
end
local function Repaint()
    local r, g, b = ns.BorderRGB()
    local lr, lg, lb = math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, b * 0.6 + 0.4)
    for _, t in ipairs(themed) do
        local o, k = t[1], t[2]
        if k == "edge" then o:SetColorTexture(r, g, b, 0.9)
        elseif k == "dim" then o:SetColorTexture(r, g, b, 0.45)
        elseif k == "hl" then o:SetColorTexture(r, g, b, 0.22)
        elseif k == "sel" then o:SetColorTexture(r, g, b, 0.18)
        elseif k == "glow" then o:SetVertexColor(r, g, b, 0.35)
        elseif k == "bolt" then o:SetVertexColor(lr, lg, lb, 0.55)
        elseif k == "check" then o:SetVertexColor(lr, lg, lb, 1)
        elseif k == "text" then o:SetTextColor(lr, lg, lb) end
    end
end

local function Frame1px(f, bgA)
    local e = Paint(f:CreateTexture(nil, "BACKGROUND", nil, -2), "dim")
    e:SetAllPoints()
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.05, 0.05, 0.08, bgA or 0.95)
    return e, bg
end

local function Checkbox(parent, x, y, label, path, tip)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(18, 18)
    cb:SetPoint("TOPLEFT", x + 3, y - 3)
    Frame1px(cb)
    local chk = Paint(cb:CreateTexture(nil, "ARTWORK"), "check")
    chk:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    chk:SetPoint("TOPLEFT", -4, 4)
    chk:SetPoint("BOTTOMRIGHT", 4, -4)
    cb:SetCheckedTexture(chk)
    local hl = Paint(cb:CreateTexture(nil, "HIGHLIGHT"), "hl")
    hl:SetAllPoints()
    local t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 7, 0)
    t:SetText(label)
    cb:SetHitRectInsets(0, -math.min(220, t:GetStringWidth() + 8), -3, -3)
    cb:SetScript("OnClick", function(self)
        Set(path, self:GetChecked() and true or false)
        ns.SafeApply()
    end)
    Tip(cb, label, tip)
    cb.Refresh = function(self) self:SetChecked(Get(path) and true or false) end
    widgets[#widgets + 1] = cb
    return cb
end

local function PushButton(parent, x, y, w, label, onClick, tipTitle, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", x, y)
    Frame1px(b)
    local hl = Paint(b:CreateTexture(nil, "HIGHLIGHT"), "hl")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetPushedTextOffset(1, -1)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    if tipTitle then Tip(b, tipTitle, tip) end
    return b
end

local function Heading(parent, x, y, text)
    local t = Paint(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), "text")
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(text)
    Index(text, "", t)
    local line = Paint(parent:CreateTexture(nil, "ARTWORK"), "dim")
    line:SetHeight(1)
    line:SetPoint("LEFT", t, "RIGHT", 8, 0)
    line:SetWidth(math.max(10, 236 - t:GetStringWidth() - 20))
    return t
end

-- w = how wide (a left column note next to a right column needs 236); otherwise it runs to the page's edge
local function Note(parent, x, y, text, w)
    local t = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    t:SetPoint("TOPLEFT", x, y)
    if w then t:SetWidth(w) else t:SetPoint("RIGHT", parent, "RIGHT", -12, 0) end
    t:SetJustifyH("LEFT")
    t:SetText(text)
    return t
end

-- label: value  [-] [+]
local function Stepper(parent, x, y, label, path, step, minV, maxV, fmt, tip)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(210, 22)
    holder:SetPoint("TOPLEFT", x, y)
    holder:EnableMouse(true)
    local t = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", 0, 0)
    local function Change(d)
        local v = (Get(path) or 0) + d
        v = math.floor(v / step + 0.5) * step
        Set(path, math.max(minV, math.min(maxV, v)))
        ns.SafeApply()
    end
    local tipText = (tip and (tip .. "\n") or "") .. ("Range %s to %s."):format(minV, maxV)
    PushButton(holder, 152, 0, 24, "-", function() Change(-step) end, label, tipText)
    PushButton(holder, 180, 0, 24, "+", function() Change(step) end, label, tipText)
    Tip(holder, label, tipText)
    holder.Refresh = function() t:SetText(("%s: " .. (fmt or "%d")):format(label, Get(path) or 0)) end
    widgets[#widgets + 1] = holder
    return holder
end

-- label: value, with a bar you drag underneath (mouse wheel works too). Applies a moment after you stop.
local function Slider(parent, x, y, label, path, step, minV, maxV, fmt, tip)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(210, 34)
    holder:SetPoint("TOPLEFT", x, y)
    local t = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", 0, 0)
    local function Show(v) t:SetText(("%s: " .. (fmt or "%d")):format(label, v)) end
    local s = CreateFrame("Slider", nil, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("TOPLEFT", 3, -19)
    s:SetSize(200, 8)
    Frame1px(s)
    local thumb = Paint(s:CreateTexture(nil, "OVERLAY"), "edge")
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:SetHitRectInsets(-4, -4, -6, -6)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
    local quiet, pending
    s:SetScript("OnValueChanged", function(_, v)
        if quiet then return end
        v = math.floor(v / step + 0.5) * step
        Show(v)
        if Get(path) == v then return end
        Set(path, v)
        if not pending then
            pending = true
            C_Timer.After(0.15, function() pending = false ns.SafeApply() end)
        end
    end)
    local tipText = (tip and (tip .. "\n") or "") .. ("Range %s to %s. Drag, or use the mouse wheel."):format(minV, maxV)
    Tip(s, label, tipText)
    Tip(holder, label, tipText)
    holder.Refresh = function()
        local v = Get(path) or minV
        quiet = true
        s:SetValue(v)
        quiet = false
        Show(v)
    end
    widgets[#widgets + 1] = holder
    return holder
end

local TextBox   -- text box widget: defined further down, declared here so earlier pages (Minimap) can use it

local function Pretty(s)
    return (tostring(s):gsub("^%l", string.upper))
end

-- cycles db[path] through a list of choices
local function Choice(parent, x, y, w, label, path, choices, tip)
    local b = PushButton(parent, x, y, w, "", function(_, mouse)
        local cur, idx = Get(path), 1
        for i, c in ipairs(choices) do if c == cur then idx = i end end
        local dir = (mouse == "RightButton") and -1 or 1
        Set(path, choices[(idx - 1 + dir) % #choices + 1])
        ns.SafeApply()
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.Refresh = function(self) self:SetText(label .. ": " .. Pretty(Get(path))) end
    local list = {}
    for _, c in ipairs(choices) do list[#list + 1] = Pretty(c) end
    Tip(b, label, (tip and (tip .. "\n\n") or "") .. "Options: " .. table.concat(list, ", ")
        .. "\nLeft-click: next   Right-click: previous")
    widgets[#widgets + 1] = b
    return b
end

local function Action(parent, x, y, w, getText, onClick, tipTitle, tip)
    local b = PushButton(parent, x, y, w, "", function() onClick() ns.SafeApply() end, tipTitle, tip)
    b.Refresh = function(self) self:SetText(getText()) end
    widgets[#widgets + 1] = b
    return b
end

local function Dynamic(fs, getText)
    widgets[#widgets + 1] = { Refresh = function() fs:SetText(getText()) end }
end

local function NextMod(cur, other)
    local order = { "SHIFT", "CTRL", "ALT" }
    local idx = 1
    for i, m in ipairs(order) do if m == cur then idx = i end end
    for step = 1, 3 do
        local m = order[(idx + step - 1) % 3 + 1]
        if m ~= other then return m end
    end
    return cur
end


---------------------------------------------------------------------------
-- Copy / paste box for profile and macro strings
---------------------------------------------------------------------------
local copyBox
function ns.ShowCopyBox(label, text, onImport)
    if not copyBox then
        local f = CreateFrame("Frame", "UglyUICopyBox", UIParent)
        f:SetSize(520, 260)
        f:SetPoint("CENTER", 0, 60)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        tinsert(UISpecialFrames, "UglyUICopyBox")
        local edge = Paint(f:CreateTexture(nil, "BACKGROUND", nil, -2), "edge")
        edge:SetAllPoints()
        local bg = f:CreateTexture(nil, "BACKGROUND", nil, -1)
        bg:SetPoint("TOPLEFT", 2, -2)
        bg:SetPoint("BOTTOMRIGHT", -2, 2)
        bg:SetColorTexture(0.03, 0.03, 0.05, 0.97)
        f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.label:SetPoint("TOPLEFT", 14, -12)
        f.label:SetPoint("RIGHT", -14, 0)
        f.label:SetJustifyH("LEFT")
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 14, -36)
        sf:SetPoint("BOTTOMRIGHT", -34, 48)
        Frame1px(sf, 0.5)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(460)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.edit = eb
        f.import = PushButton(f, 14, -220, 150, "Import", function()
            if f.onImport then f.onImport(eb:GetText()) end
            f:Hide()
        end, "Import", "Reads the pasted string. Nothing in it is ever run as code.")
        f.close = PushButton(f, 356, -220, 150, "Close", function() f:Hide() end, "Close", "Esc also closes this box.")
        copyBox = f
    end
    copyBox.label:SetText(label or "")
    copyBox.onImport = onImport
    copyBox.import:SetShown(onImport ~= nil)
    copyBox.edit:SetText(text or "")
    copyBox:Show()
    copyBox.edit:SetFocus()
    copyBox.edit:HighlightText()
    Repaint()
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local L, R = 12, 262
local PAGES = {}

PAGES[#PAGES + 1] = { "General", function(p)
    Heading(p, L, -6, "Status")
    local status = Note(p, L, -24, "")
    Dynamic(status, function()
        local db = DB()
        return "Controller bar: " .. ns.PadStatus()
            .. "\nMouse bar: " .. (db.showMouse and "|cff55ff55on|r" or "off")
            .. "    Touchpad: " .. (db.touch.show and "|cff55ff55on|r" or "off")
            .. "    Ticker: " .. ((db.ticker and db.ticker.enabled) and "|cff55ff55on|r" or "off")
            .. ("\nModules loaded: %d of %d  (Modules tab)"):format(ns.LoadedModuleCount())
    end)

    Heading(p, L, -62, "Bars")
    Checkbox(p, L, -80, "Lock bars", "locked",
        "Uncheck to show green movers on every bar and frame so you can drag them, and to drag spells on/off freely. "
        .. "While locked, hold Alt to drag a spell off a button.")
    Checkbox(p, L, -104, "Compact mode", "compact", "Smaller buttons, tighter spacing and fewer labels on the controller and mouse bars.")
    Checkbox(p, L, -128, "Controller glyphs", "showGlyphs", "The little D-pad arrows, Y/B/X/A letters and mouse markers on each button.")
    Checkbox(p, L, -152, "Key labels", "showKeys", "Show the bound key on each button (mouse: WU = wheel up, M3 = middle, c/a/s = Ctrl/Alt/Shift).")
    Checkbox(p, L, -176, "Flash on press", "flashOnPress", "Briefly light up a button when it fires - handy to see which input your macro used.")
    Checkbox(p, R, -140, "Hide 'not ready yet' errors", "quietNotReady",
        "No red 'Spell is not ready yet' / 'Ability is not ready yet' text and no voice line when you mash a button on cooldown. Other errors still show.")
    Checkbox(p, R, -164, "Hide 'not enough energy' too", "quietResource",
        "Also hides 'Not enough energy / rage / mana', 'No combo points' and 'You have no target'.")
    Checkbox(p, R, -188, "Resize grips on windows", "resizeGrips",
        "A drag corner at the bottom-right of UglyUI's panels (bags, Uggo, Treasurer, vendor list...) and Blizzard's windows (character, spellbook, vendor, quest log, map...). "
        .. "Drag it to make the panel bigger or smaller; right-click it for normal size. 'Reset positions & size' puts them all back.")
    Checkbox(p, R, -210, "Drag Blizzard windows by title", "dragBlizz",
        "Drag the character, spellbook, vendor, quest log and other Blizzard windows by their title bar. They stay where you put them. "
        .. "Not in combat. 'Reset positions & size' puts them back.")

    Heading(p, R, -62, "Out-of-combat fade")
    Stepper(p, R, -80, "Faded opacity", "fadeAlpha", 0.05, 0, 1, "%.2f",
        "How see-through bars become out of combat (each bar has its own 'Fade out of combat' box). Mouse over a bar to bring it back.")
    PushButton(p, R, -108, 206, "Reset positions & size", function() ns.ResetPositions() end,
        "Reset positions & size", "Puts every bar and frame back in its default spot and size.")

    Heading(p, L, -214, "Keybinds")
    local bindBtn = PushButton(p, L, -232, 206, "Keybind mode", function()
        if cfg.bindActive then ns.ExitBindMode() else ns.EnterBindMode() end
    end, "Keybind mode",
        "Hover any button on any bar and press a key, scroll the wheel, or click middle/side mouse buttons. "
        .. "Controller buttons work on the controller bar. Right-click a button to clear it, Esc to finish.")
    bindBtn.Refresh = function(self) self:SetText(cfg.bindActive and "Done binding" or "Keybind mode") end
    widgets[#widgets + 1] = bindBtn
    PushButton(p, R, -232, 206, "Fill my bars", function() if ns.FillBars then ns.FillBars(true) end end, "Fill my bars",
        "Puts the spells you know on the empty buttons of the bars you use, most useful first (in the rotation "
        .. "helper's order). Nothing already on a button is moved. Run it after you learn new spells. Also /ufill.")
    Note(p, L, -262, "Drag spells and macros onto the bars (unlock the bars, or hold Alt). Mouse bar = action slots "
        .. "109-120. Controller bar and touchpad share the same slots as Blizzard's controller UI, so all three show the same spells.")

    local mm = Checkbox(p, L, -330, "Minimap button", "minimap.hide",
        "Left-click opens settings, right-click locks/unlocks bars. /ugly also opens settings.")
    mm:SetScript("OnClick", function(self)
        DB().minimap.hide = not self:GetChecked()
        ns.UpdateMinimapButton()
    end)
    mm.Refresh = function(self) self:SetChecked(not DB().minimap.hide) end
    PushButton(p, R + 106, -330, 100, "Reset all", function() StaticPopup_Show("PADSTYLEBARS_RESET") end,
        "Reset all", "Resets every UglyUI setting (saved profiles are kept). Spells on your bars are not touched.")

    PushButton(p, L, -488, 206, "Run quick setup again", function() cfg:Hide() ns.ShowWelcome(true) end,
        "Quick setup", "Walks through layout, theme, flair level, class helpers and macros again.")
    PushButton(p, R, -488, 206, "Test the fanfare", function()
        if ns.FanfareTest then ns.FanfareTest() else P("turn on the Fanfare module (Modules tab) first.") end
    end,
        "Test", "Shows a sample crit banner, sound, announcer line and victory screen.")
    Heading(p, L, -370, "Quick layout")
    local tips = {
        controller = "Just the controller bar.", mouse = "Just the mouse-wheel bar.",
        both = "Controller bar and mouse bar together.", touch = "Just the touchpad (sticks + touch buttons).",
        standard = "Blizzard-style action bars drawn in your theme, using your normal keybinds.",
        stdmouse = "Standard bars plus the mouse-wheel bar.",
        none = "No action bars at all - not UglyUI's, not Blizzard's. For bank alts and crafters. Picking another layout brings Blizzard's back.",
    }
    for i, m in ipairs(ns.LAYOUT_MODES) do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        PushButton(p, L + col * 160, -390 - row * 28, 152, m.name, function() ns.ApplyLayoutMode(m.key) end,
            m.name, tips[m.key] .. "\nOnly changes which bars are shown; fine-tune on each bar's tab.")
    end
end }

PAGES[#PAGES + 1] = { "Themes", function(page)
    -- two tabs: the themes, and the holiday decorations that go on top of any of them
    local frames, btns = {}, {}
    local function Select(i)
        for j, f in ipairs(frames) do f:SetShown(j == i) end
        for j, b in ipairs(btns) do
            local on = j == i
            b.bar:SetShown(on)
            b:GetFontString():SetTextColor(on and 1 or 0.7, on and 1 or 0.7, on and 1 or 0.75)
        end
    end
    local function Tab(i, name, tip)
        local b = PushButton(page, L + (i - 1) * 166, -2, 162, name, function() Select(i) end, name, tip)
        b.bar = Paint(b:CreateTexture(nil, "OVERLAY"), "edge")
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 1, 1)
        b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        btns[i] = b
        local f = CreateFrame("Frame", nil, page)
        f:SetPoint("TOPLEFT", 0, -26)
        f:SetPoint("BOTTOMRIGHT")
        f.selectTab = function() Select(i) end   -- the settings search uses this
        frames[i] = f
        return f
    end
    local p = Tab(1, "Themes", "Colors, shapes and screen-edge art, all in one click.")
    local h = Tab(2, "Holidays", "Snow, outfits and decorations by the calendar, over whatever theme you use.")

    Heading(h, L, -8, "Holiday decorations")
    Choice(h, L, -28, 300, "Holiday", "holiday.mode", ns.HOLIDAY_MODES,
        "Auto: decorations come and go with the calendar. Off: none, ever. Or pick a holiday to keep it up all the time, over any theme.")
    local now = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    now:SetPoint("TOPLEFT", L + 310, -34)
    widgets[#widgets + 1] = { Refresh = function()
        local k = ns.HolidayKey and ns.HolidayKey()
        now:SetText(DB().holiday.mode == "Auto" and (k and "|cff55ff55on now|r" or "nothing today") or "")
    end }
    Checkbox(h, L, -64, "Falling snow, confetti, bats...", "holiday.falling", "Snow at Christmas, confetti and fireworks for New Year's and the 4th of July, hearts, clovers, blossoms, bats and candy, autumn leaves. "
        .. "It stays behind your windows. With Minimal flair, Auto leaves this off.")
    Slider(h, L, -94, "How much", "holiday.amount", 0.1, 0.2, 2, "%.1f", "More or fewer things in the air.")
    Checkbox(h, L, -134, "Keep it falling in combat", "holiday.inCombat", "Off: it fades out when a fight starts and comes back after.")
    Checkbox(h, L, -158, "Holiday screen edges", "holiday.edges", "When you pick a holiday yourself, its art goes around the screen instead of your theme's. "
        .. "On Auto your theme keeps its own edges. Needs the Screen edge art module.")
    Checkbox(h, L, -182, "Uggo dresses up", "holiday.uggo", "An outfit and a hello for each day. Needs Ugly Uggo AI.")
    Checkbox(h, L, -206, "Pets dress up", "holiday.pets", "Hats on every pet, and a holiday arena for pet battles. The arena needs the Ugly Pets Pack.")
    Checkbox(h, L, -230, "April Fools jokes", "holiday.jokes", "On April 1st Uggo hangs upside down until you click his face, and your pets moonwalk. "
        .. "Looks only: nothing pops up in a fight, and nothing about your bars, targets or numbers changes.")
    Heading(h, L, -268, "Holiday themes")
    Checkbox(h, L, -286, "Switch to the holiday's theme, once", "holiday.theme", "On Auto, the Christmas, Valentine's, St. Patrick's, Easter, 4th of July, Halloween and Thanksgiving themes each go on one time when their holiday starts. Change it and it stays "
        .. "changed. If you leave it, your old look comes back when the holiday is over (after New Year's Day for Christmas).")
    local undo = PushButton(h, L, -316, 206, "Put my old look back", function()
        ns.P(ns.HolidayRestore() and "your old look is back." or "nothing to undo: you're on a look you picked yourself.")
    end, "Old look", "Undoes the automatic switch to a holiday theme. Also |cffffd200/uholiday undo|r.")
    widgets[#widgets + 1] = { Refresh = function() undo:SetAlpha(ns.HolidayHasOldLook() and 1 or 0.4) end }
    Note(h, L, -352, "Decorations are separate from themes: keep Halloween up all year on the Ice theme if you like. "
        .. "|cffffd200/uholiday halloween|r does the same from chat, |cffffd200/uholiday auto|r goes back to the calendar.")

    Heading(p, L, -6, "Theme presets")
    Note(p, L, -24, "One click restyles everything: colors, button shapes, underlays, screen-edge art and the XP bar. "
        .. "Turn on Viewport and the XP bar to see the full effect.")
    for i, th in ipairs(ns.THEMES) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local b = PushButton(p, L + col * 250, -56 - row * 52, 238, "", function() ns.ApplyTheme(th.key) end, th.name, th.desc)
        b:SetHeight(46)
        local ic = CreateFrame("Frame", nil, b)
        ic:SetSize(34, 34)
        ic:SetPoint("LEFT", 6, 0)
        local ring = ns.MaskedTex(ic, "ARTWORK", "circle")
        ring:SetAllPoints()
        local r, g, bl = ns.ColorRGB(th.color)
        ring:SetColorTexture(r, g, bl, 1)
        local icon = ns.MaskedTex(ic, "ARTWORK", "circle", 1)
        ns.Inset(icon, ic, 2)
        icon:SetTexture(th.icon)
        local name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        name:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, -2)
        name:SetText(th.name)
        name:SetTextColor(math.min(1, r * 0.6 + 0.4), math.min(1, g * 0.6 + 0.4), math.min(1, bl * 0.6 + 0.4))
        local sel = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sel:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 8, 2)
        widgets[#widgets + 1] = { Refresh = function() sel:SetText(DB().theme == th.key and "|cff55ff55current theme|r" or "click to apply") end }
        local bfs = b:GetFontString() if bfs then bfs:SetText("") end
    end
    local below = -56 - math.ceil(#ns.THEMES / 2) * 52 - 6
    Checkbox(p, L, below, "Themes change button shapes", "themeShapes",
        "Off = themes only change colors, underlays, edge art and the XP bar, and leave your shapes alone.")
    Note(p, L, below - 30, "After applying a theme you can still tweak anything on the other tabs. Save the result as a profile to keep it.")
    Select(1)
end }

PAGES[#PAGES + 1] = { "Profiles", function(p)
    Heading(p, L, -6, "Save current setup")
    local box = CreateFrame("EditBox", nil, p)
    box:SetSize(250, 24)
    box:SetPoint("TOPLEFT", L, -26)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(6, 6, 0, 0)
    Frame1px(box)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) ns.SaveProfile(self:GetText()) self:ClearFocus() end)
    Tip(box, "Profile name", "Type a name, then press Enter or Save. Saving with an existing name overwrites it.")
    PushButton(p, L + 258, -27, 90, "Save", function() ns.SaveProfile(box:GetText()) box:ClearFocus() end,
        "Save profile", "Saves every UglyUI setting (layout, positions, theme, keybinds) under this name. "
        .. "Profiles are shared by all your characters.")

    Heading(p, L, -70, "Saved profiles")
    local empty = Note(p, L, -92, "No profiles yet.")
    local rows = {}
    for i = 1, 10 do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(470, 26)
        row:SetPoint("TOPLEFT", L, -88 - (i - 1) * 30)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("LEFT", 4, 0)
        row.load = PushButton(row, 270, -2, 90, "Load", function() ns.LoadProfile(row.profile) end,
            "Load profile", "Replaces your current settings with this profile. Save first if you want to keep what you have.")
        row.del = PushButton(row, 366, -2, 90, "Delete", function()
            StaticPopup_Show("PADSTYLEBARS_DELETE_PROFILE", row.profile, nil, row.profile)
        end, "Delete profile", "Removes this saved profile (asks first).")
        rows[i] = row
    end
    -- this character / import / export
    local charBtn = PushButton(p, L, -398, 300, "", function(_, btn)
        local names = ns.ProfileNames()
        local cur = ns.GetCharProfile()
        local idx = 0
        for i, n in ipairs(names) do if n == cur then idx = i end end
        idx = idx + ((btn == "RightButton") and -1 or 1)
        if idx > #names then idx = 0 elseif idx < 0 then idx = #names end
        ns.SetCharProfile(names[idx])
    end, "Auto-load for this character",
        "Pick a saved profile that loads every time you log in on this character. Left-click: next  Right-click: previous.")
    charBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    widgets[#widgets + 1] = { Refresh = function()
        charBtn:SetText("This character loads: " .. (ns.GetCharProfile() or "nothing (uses current)"))
    end }
    PushButton(p, L, -430, 180, "Export current setup", function()
        ns.ShowCopyBox("Copy this string (Ctrl+C) and share it:", ns.ExportCurrentProfile())
    end, "Export", "Turns your whole current setup into a text string you can share or keep somewhere safe.")
    PushButton(p, L + 188, -430, 180, "Import a string...", function()
        ns.ShowCopyBox("Paste an UglyUI profile or macro string (Ctrl+V), then Import:", "", ns.ImportString)
    end, "Import", "Paste a profile string (saved as a new profile) or a macro sequence string (added to the Macros tab).")

    Heading(p, L, -468, "This character's settings")
    local modeBtn = PushButton(p, L, -488, 300, "", function()
        local want = not ns.CharSettingsOn()
        ns.SetCharSettings(want)
        StaticPopup_Show("UGLYUI_RELOAD_SETTINGS", want and "This character will use its own settings (starting as a copy of the shared ones)."
            or "This character will go back to the shared settings.")
        ns.RefreshConfig()
    end, "Shared or just this character",
        "Shared: every character uses the same UglyUI setup. Just this character: this one gets its own copy to change freely. "
        .. "Auction prices, every character's gold, quest givers you've met and high scores stay shared either way. Takes a reload.")
    widgets[#widgets + 1] = { Refresh = function()
        local on, live = ns.CharSettingsOn(), ns.CharSettingsLive()
        modeBtn:SetText(("Using: %s%s"):format(on and "|cffffd200just this character|r" or "|cff4fe8ffshared by all characters|r",
            on ~= live and "  |cffff8888(reload to switch)|r" or ""))
    end }
    PushButton(p, L + 308, -488, 160, "Forget this character's", function()
        StaticPopup_Show("UGLYUI_FORGET_CHAR")
    end, "Forget this character's settings", "Throws away this character's own settings and goes back to the shared ones (reloads).")

    widgets[#widgets + 1] = { Refresh = function()
        local names = ns.ProfileNames()
        empty:SetShown(#names == 0)
        for i, row in ipairs(rows) do
            local n = names[i]
            row.profile = n
            row:SetShown(n ~= nil)
            if n then row.name:SetText(n) end
        end
    end }
end }

PAGES[#PAGES + 1] = { "Standard Bars", function(p)
    Heading(p, L, -6, "Standard action bars")
    Checkbox(p, L, -24, "Use standard bars", "std.enabled",
        "Blizzard's usual action bar layout rebuilt with UglyUI buttons: your shapes, borders, underlays and theme. "
        .. "Same action slots as Blizzard's bars and your normal keybinds.")
    Checkbox(p, L, -48, "Hide Blizzard's bars", "std.hideBlizzard", "Hide the default bars (and their art) that these replace.")
    Checkbox(p, L, -72, "Fade out of combat", "std.fade", "Fade these bars out of combat (opacity on the General tab).")
    Choice(p, L, -102, 206, "Button shape", "std.shape", ns.BUTTON_SHAPES, "Shape of the standard bar buttons.")
    Stepper(p, L, -130, "Button size", "std.size", 2, 24, 70, nil, "Size of each button.")
    Stepper(p, L, -156, "Spacing", "std.spacing", 1, 0, 20, nil, "Gap between buttons.")
    Stepper(p, L, -182, "Buttons per row", "std.perRow", 1, 1, 12, nil, "12 = one long row, 6 = two rows, 4 = three rows...")
    Stepper(p, L, -208, "Scale", "std.scale", 0.05, 0.4, 2.5, "%.2f", "Size of all the standard bars.")

    Heading(p, R, -6, "Bars")
    Checkbox(p, R, -24, "Main bar (slots 1-12)", "std.bars.main", "Pages like Blizzard's main bar (Shift+number keys, stances).")
    Checkbox(p, R, -48, "Bottom left (61-72)", "std.bars.bottomLeft", "Blizzard's bottom left bar.")
    Checkbox(p, R, -72, "Bottom right (49-60)", "std.bars.bottomRight", "Blizzard's bottom right bar.")
    Checkbox(p, R, -96, "Right bar (25-36)", "std.bars.right", "Blizzard's right side bar.")
    Checkbox(p, R, -120, "Right bar 2 (37-48)", "std.bars.right2", "Blizzard's second right side bar.")
    Checkbox(p, R, -144, "Right bars vertical", "std.rightVertical", "Stack the right bars in a single column like Blizzard does.")
    Note(p, L, -250, "Tip: the 'Standard' and 'Standard + Mouse' buttons on the General tab switch to this layout in one click.")
end }

PAGES[#PAGES + 1] = { "Sidebars", function(p)
    Heading(p, L, -6, "Sidebars")
    Note(p, L, -24, "Up to three extra action bars that work with any layout - controller, mouse, touchpad or standard bars. "
        .. "Pick a sidebar below and set it up. Drag spells onto them like any bar.")
    Choice(p, L, -60, 206, "Setting up", "sidebars.edit", { "1", "2", "3" }, "Which sidebar the settings below are for.")
    local subs = {}
    for n = 1, 3 do
        local s = CreateFrame("Frame", nil, p)
        s:SetAllPoints()
        subs[n] = s
        local set = ns.SIDEBAR_SETS and ns.SIDEBAR_SETS[n] or { start = 133 + n * 12, blizz = "Action Bar " .. (n + 5) }
        local b = "sidebars.bars." .. n .. "."
        Checkbox(s, L, -92, "Show sidebar " .. n, b .. "on", "Turn this sidebar on or off. Also |cffffd200/usb " .. n .. "|r.")
        Checkbox(s, L, -116, "Vertical", b .. "vertical", "On = buttons go down in a column. Off = across in a row.")
        Stepper(s, L, -146, "Buttons", b .. "buttons", 1, 1, 12, nil, "How many buttons this sidebar has.")
        Stepper(s, L, -172, "Rows / columns", b .. "lines", 1, 1, 12, nil,
            "1 = a single line. 2 = two columns (vertical) or two rows (horizontal), and so on.")
        Stepper(s, L, -198, "Button size", b .. "size", 2, 20, 70, nil, "Size of each button.")
        Stepper(s, L, -224, "Spacing", b .. "spacing", 1, 0, 20, nil, "Gap between buttons.")
        Stepper(s, L, -250, "Scale", b .. "scale", 0.05, 0.4, 2.5, "%.2f", "Size of the whole sidebar.")
        Choice(s, L, -280, 206, "Button shape", b .. "shape", ns.BUTTON_SHAPES, "Shape of this sidebar's buttons.")
        Checkbox(s, L, -308, "Fade out of combat", b .. "fade", "Fade this sidebar out of combat (opacity on the General tab).")
        Heading(s, R, -92, "Sidebar " .. n)
        Note(s, R, -110, ("Uses action slots %d-%d (Blizzard's %s), so it never clashes with UglyUI's other bars.\n\n"
            .. "|cffffd200Keys:|r bind them in the game's Key Bindings under %s - those keys press this sidebar.\n\n"
            .. "|cffffd200Moving it:|r untick Lock bars on the General tab, drag the green box, then lock again."):format(
            set.start, set.start + 11, set.blizz, set.blizz))
    end
    widgets[#widgets + 1] = { Refresh = function()
        local cur = tonumber(Get("sidebars.edit")) or 1
        for n, s in ipairs(subs) do s:SetShown(n == cur) end
    end }
end }

PAGES[#PAGES + 1] = { "Fishing", function(p)
    Heading(p, L, -6, "Fishing")
    Note(p, L, -24, "Everything here works while a fishing pole is in your hands. |cffffd200/ufish|r shows or hides the panel, "
        .. "|cffffd200/ufish reset|r clears the catch log.")
    Checkbox(p, L, -60, "Fishing panel", "fish.panel", "Pops up when you equip a pole: skill, lure time, this trip, and what bites in this zone.")
    Checkbox(p, L, -84, "Double right-click to cast", "fish.easyCast", "Double right-click anywhere in the world to cast. Single right-clicks still work like normal. Not in combat or mounted.")
    Checkbox(p, L, -108, "Louder splash", "fish.loud", "While you fish: game sounds up, music and ambience off, so you hear the bobber. Your volume comes back when you put the pole away or stop casting for two minutes.")
    Stepper(p, L, -134, "Sound while fishing", "fish.sfx", 0.1, 0.1, 1, "%.1f", "How loud game sounds get while you fish (1.0 = full).")
    Checkbox(p, L, -162, "Auto loot while fishing", "fish.autoLoot", "Catches go straight to your bags. Your own auto loot setting comes back afterwards.")
    Checkbox(p, L, -186, "Lure warning", "fish.lureWarn", "A sound and a chat line when your lure runs out while you're fishing.")
    PushButton(p, L, -220, 206, "Show the panel", function() if SlashCmdList.UGLYUIFISH then SlashCmdList.UGLYUIFISH("") end end,
        "Show the panel", "Shows or hides the fishing panel.")
    PushButton(p, L, -248, 206, "Clear the catch log", function() if ns.FishResetLog then ns.FishResetLog() end end,
        "Clear the catch log", "Forgets everything you've caught in every zone.")
    Heading(p, R, -60, "How to fish")
    Note(p, R, -78, "1. Learn Fishing from a fishing trainer and buy a pole from a fishing supply vendor.\n\n2. Equip the pole and "
        .. "face some water. Double right-click (or click Cast).\n\n3. When the bobber splashes, right-click it.\n\n"
        .. "Lures add skill for 10 minutes - more skill, fewer fish get away. If the panel says lots get away, fish easier water "
        .. "or use a better lure.")
end }

-- Where Uggo's learned answers came from (UggoAI\UggoLearned.lua fills ns.UGGO_LEARNED_INFO; it loads with Uggo)
local function UggoCredits()
    local i = ns.UGGO_LEARNED_INFO
    if type(i) ~= "table" or not i.answers or i.answers == 0 then
        return "Questions he can't answer help him learn: they're researched and checked, then added in later updates."
    end
    local function n(x, one, many) return ("%d %s"):format(x or 0, (x == 1) and one or many) end
    local s = ("He has learned %s from %s players asked him, researched and checked by %s using %s"):format(
        n(i.answers, "extra answer", "extra answers"), n(i.questions, "question", "questions"),
        n(i.agents, "AI agent", "AI agents"), n(i.sources, "source", "sources"))
    if (i.ideasFrom or 0) > 0 then s = s .. (", with ideas from %s"):format(n(i.ideasFrom, "AI agent", "AI agents")) end
    s = s .. "."
    if (i.extended or 0) > 0 then s = s .. (" Plus %s more in his extra list."):format(i.extended) end
    return s
end

PAGES[#PAGES + 1] = { "Uggo", function(p)
    local function NoteL(...) local t = Note(...) t:SetPoint("RIGHT", p, "LEFT", R - 14, 0) return t end
    Heading(p, L, -6, "Uggo, your helper bot")
    Note(p, L, -24, (ns.UggoInstalled and not ns.UggoInstalled() and "|cffff8080Uggo is his own addon now: install Ugly Uggo AI from CurseForge "
        .. "(it needs UglyUI), then /reload.|r " or "") .. "A little robot that tells you the one thing to do next, answers questions in plain words, and gives a "
        .. "one-line tip the first time you meet something new. In combat he only calls out what to press. |cffffd200/uggo|r shows him, "
        .. "|cffffd200/uggo how do I repair|r asks him something.")
    Choice(p, L, -90, 206, "How chatty", "uggo.chat", { "quiet", "normal", "chatty" },
        "Quiet: only when you click him or ask. Normal: first-time tips and important nudges (bags full, gear breaking, quest done, "
        .. "level up). Chatty: also offers your next step every few minutes.")
    Checkbox(p, L, -120, "First-time tips", "uggo.firstTips", "One line the first time you meet a vendor, mailbox, flight master, trainer, dungeon and so on.")
    Checkbox(p, L, -144, "Little sounds", "uggo.sounds", "A soft click when he says something.")
    Checkbox(p, L, -168, "Quick-access toolbar", "uggo.toolbar", "The old row of shortcut buttons under Uggo. Off by default now: "
        .. "the same shortcuts (and more) are in the \"Quick access\" tab at the end of your chat tabs.")
    Checkbox(p, L, -192, "Dungeon and raid reminders", "uggo.dungeons", "He tells you when a dungeon opens up at your level, "
        .. "about raid attunements around level 50, and when quests in your log look worth skipping.")
    Checkbox(p, L, -216, "Explain new quests", "uggo.newQuests", "When you pick up a quest he says in one line what it wants "
        .. "(kill this, collect that, talk to someone), where it is, who to hand it in to (when he has notes) and if it looks skippable - handy with auto-accept on.")
    Checkbox(p, L, -240, "Combat calls", "uggo.combatCalls", "In a fight his bubble shows what to press next (with the spell's icon), "
        .. "when to switch to AoE (counts the enemies on you), interrupts, cooldowns that are ready and debuffs that fell off. "
        .. "Uses the same list as the combat HUD's next-casts icons. Anything the game hides in combat is skipped, never guessed.")
    Checkbox(p, R, -290, "Buff reminders", "uggo.buffNudge", "Out of combat he tells you once when a buff you keep on has run out "
        .. "(Lightning Shield, your weapon imbue, armor spells...). Not in towns, and never in a fight.")
    Checkbox(p, L, -264, "Log questions he can't answer", "uggo.logMissed", "He writes down questions he couldn't answer (and what you "
        .. "teach him), plus facts about quests he has no notes on, in their own small file - no character names. |cffffd200/uggo missed|r shows the list, |cffffd200/uggo share|r says where the file is.")
    Checkbox(p, L, -288, "Ask me to help train him", "uggo.trainHint", "When he can't answer, he asks you to pass the log on "
        .. "through our Discord (/ugly discord). With Uggo Link connected he only reminds you about once a week.")
    PushButton(p, L, -322, 206, "Show Uggo", function() if ns.UggoShow then ns.UggoShow() end end,
        "Show Uggo", "Brings him back if you closed him.")
    PushButton(p, L, -350, 206, "Show the tips again", function() if ns.UggoResetTips then ns.UggoResetTips() end end,
        "Tips again", "Forgets which first-time tips you've seen, so he shows them again.")
    PushButton(p, R, -322, 206, "Uggo help & FAQ", function() if ns.OpenConfigTab then ns.OpenConfigTab("Uggo FAQ") end end,
        "Uggo FAQ", "Setting him up, asking, teaching, combat calls, sending in his training log, all his commands.")
    PushButton(p, R, -350, 206, "Uggo Link setup", function() if ns.OpenConfigTab then ns.OpenConfigTab("Uggo Link") end end,
        "Uggo Link", "Connect Uggo to your own AI or a chatroom.")
    Heading(p, R, -90, "Using him")
    Note(p, R, -108, "Click his face (or What now?) for the next thing to do: hand in a quest, spend a talent point, "
        .. "sell junk, the best zone for XP...\n\nType a question in the box and press Enter: \"how do I repair\", "
        .. "\"what are combo points\", \"where do I turn in\".\n\nRight-click his face to shrink him to a head, "
        .. "drag it to move him (|cffffd200/uggo home|r puts him back). x hides him, |cffffd200/uggo|r brings him back.")
    NoteL(p, L, -384, "Uggo works offline - WoW addons can't go on the internet - so he answers from a built-in list "
        .. "and says so when he doesn't know. " .. UggoCredits() .. " Teach him your own answers: "
        .. "|cffffd200/uggo teach where is the mailbox = next to the inn|r (|cffffd200/uggo taught|r lists them, |cffffd200/uggo forget|r drops one).")
end }

local petsTab = 1   -- which Pets tab was open last (kept while you play)
PAGES[#PAGES + 1] = { "Pets", function(p)
    -- three tabs so everything fits in the window: PICK PETS / LOOK & FOLLOW / BATTLES
    local subs, tbtn = {}, {}
    local function ShowTab(n)
        petsTab = n
        for i, f in ipairs(subs) do f:SetShown(i == n) end
        for i, t in ipairs(tbtn) do
            t.sel:SetShown(i == n)
            t.bar:SetShown(i == n)
            t.label:SetTextColor(i == n and 1 or 0.7, i == n and 1 or 0.7, i == n and 1 or 0.74)
        end
    end
    for i, name in ipairs({ "PICK PETS", "LOOK & FOLLOW", "BATTLES" }) do
        local t = CreateFrame("Button", nil, p)
        t:SetSize(140, 24)
        t:SetPoint("TOPLEFT", L + (i - 1) * 146, -2)
        Frame1px(t, 0.85)
        t.sel = Paint(t:CreateTexture(nil, "BORDER"), "sel")
        t.sel:SetPoint("TOPLEFT", 1, -1)
        t.sel:SetPoint("BOTTOMRIGHT", -1, 1)
        t.bar = Paint(t:CreateTexture(nil, "OVERLAY"), "edge")
        t.bar:SetHeight(2)
        t.bar:SetPoint("BOTTOMLEFT", 1, 1)
        t.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        local hl = Paint(t:CreateTexture(nil, "HIGHLIGHT"), "hl")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        t.label = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t.label:SetPoint("CENTER", 0, 1)
        t.label:SetText(name)
        t:SetScript("OnClick", function() ShowTab(i) end)
        tbtn[i] = t
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("TOPLEFT", 0, -34)
        f:SetPoint("BOTTOMRIGHT")
        subs[i] = f
    end

    ---------------------------------------------------------------- PICK PETS
    local s1 = subs[1]
    local hint = s1:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", L, -2)
    hint:SetWidth(510)
    hint:SetJustifyH("LEFT")
    local list = ns.PETS_LIST or {}
    local TW, TH, GAP, COLS = 96, 100, 6, 5
    local GY = -34
    local tiles = {}
    for i, def in ipairs(list) do
        local t = CreateFrame("Button", nil, s1)
        t:SetSize(TW, TH)
        t:SetPoint("TOPLEFT", L + ((i - 1) % COLS) * (TW + GAP), GY - math.floor((i - 1) / COLS) * (TH + GAP))
        Frame1px(t, 0.6)
        t.sel = Paint(t:CreateTexture(nil, "BORDER"), "sel")
        t.sel:SetPoint("TOPLEFT", 1, -1)
        t.sel:SetPoint("BOTTOMRIGHT", -1, 1)
        t.edge = {}
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local e = Paint(t:CreateTexture(nil, "OVERLAY"), "edge")
            if side == "TOP" or side == "BOTTOM" then e:SetHeight(2) e:SetPoint(side .. "LEFT") e:SetPoint(side .. "RIGHT")
            else e:SetWidth(2) e:SetPoint("TOP" .. side) e:SetPoint("BOTTOM" .. side) end
            t.edge[#t.edge + 1] = e
        end
        local hl = Paint(t:CreateTexture(nil, "HIGHLIGHT"), "hl")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        local pic = t:CreateTexture(nil, "ARTWORK")
        pic:SetSize(80, 80)
        pic:SetPoint("TOP", 0, -2)
        if ns.PetsPortrait then ns.PetsPortrait(pic, def.key) end
        t.pic = pic
        local name = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("BOTTOM", 0, 6)
        name:SetText(def.name)
        -- follower number (1 = your main pet) on the pets that are following you
        t.num = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        t.num:SetPoint("TOPRIGHT", -6, -4)
        t:SetScript("OnClick", function()
            if ns.PetsPick then ns.PetsPick(def.key) elseif ns.PetsSet then ns.PetsSet(def.key) end
            ns.SafeApply()
        end)
        Tip(t, def.name, def.desc)
        t.key = def.key
        tiles[#tiles + 1] = t
    end
    local y = GY - math.max(1, math.ceil(#list / COLS)) * (TH + GAP) - 8
    Choice(s1, L, y, 206, "Followers", "pets.followers", { "1", "2", "3" },
        "How many pets follow you (up to 3). With 2 or 3, click pets in the list to choose who follows you; "
        .. "any open slot is filled from your battle team (Ugly Pets Pack). Also |cffffd200/upets follow 1-3|r.")
    Checkbox(s1, R, y + 2, "Show my pet", "pets.show", "Hide or show your pets without turning the module off. Also |cffffd200/upets|r.")
    Checkbox(s1, R, y - 22, "Random pet each login", "pets.random", "A different main pet keeps you company every time you log in.")
    widgets[#widgets + 1] = { Refresh = function()
        local want = math.max(1, math.min(3, tonumber(Get("pets.followers")) or 1))
        local active = ns.PetsActive and ns.PetsActive() or { Get("pets.pet") or "uggo" }
        local pos = {}
        for i, k in ipairs(active) do pos[k] = i end
        for _, t in ipairs(tiles) do
            if ns.PetsPortrait then ns.PetsPortrait(t.pic, t.key) end   -- follows the Look setting
            local n = pos[t.key]
            t.sel:SetShown(n ~= nil)
            for _, e in ipairs(t.edge) do e:SetShown(n ~= nil) e:SetAlpha(n == 1 and 1 or 0.6) end
            t.num:SetText(want > 1 and n and tostring(n) or "")
        end
        if want == 1 then
            hint:SetText("Click a pet to make it yours. Set |cffffd200Followers|r to 2 or 3 to have more pets walk with you. "
                .. "|cffffd200/upets|r hides or shows it." .. (ns.PETS_PACK and "" or " More pets and pet battles: get the Ugly Pets Pack addon."))
        else
            hint:SetText(("%d pets follow you (numbered). Click a pet to add it, click a numbered pet to make it your main pet (|cffffd2001|r). "
                .. "Lower |cffffd200Followers|r to have fewer."):format(want))
        end
    end }

    ---------------------------------------------------------------- LOOK & FOLLOW
    local s2 = subs[2]
    Choice(s2, L, -4, 206, "Side", "pets.side", { "auto", "left", "right" },
        "Auto: it keeps whichever side of you it's on after you turn, avoids being hidden behind you, and strolls over to the other side now and then. Left / Right: always that side.")
    Slider(s2, L, -36, "Size", "pets.size", 0.05, 0.5, 2, "%.2f", "How big your pets are.")
    Slider(s2, L, -76, "Distance behind you", "pets.back", 0.1, 1, 5, "%.1f", "How many yards behind you it walks (smaller pets stay a bit closer).")
    Stepper(s2, L, -120, "Camera tilt guess", "pets.pitch", 2, -10, 60, nil,
        "Addons can't read the camera's tilt, so it's guessed. Raise it if your pet seems to float, lower it if it sinks into the ground.")
    PushButton(s2, L, -160, 206, "Reset pet settings", function()
        if ns.PetsCommand then ns.PetsCommand("reset") end
        ns.SafeApply()
    end, "Reset", "Size, side, fades and the camera guesses go back to the defaults. Keeps your pets.")
    Heading(s2, R, -4, "Fade out")
    Checkbox(s2, R, -22, "While swimming", "pets.fadeSwim", "It fades out in the water and pops back next to you when you climb out.")
    Checkbox(s2, R, -46, "Inside buildings", "pets.fadeIndoors", "Fades out indoors, where the camera gets cramped. Most dungeons count as indoors too.")
    Checkbox(s2, R, -70, "In combat", "pets.fadeCombat", "Fades out when a fight starts and back in a moment after it ends.")
    Checkbox(s2, R, -94, "See-through over mobs", "pets.fadeMobs", "Goes see-through when it stands over a mob on your screen. Works for mobs that show a nameplate.")

    ---------------------------------------------------------------- BATTLES
    local s3 = subs[3]
    PushButton(s3, L, -4, 206, "Battle team & practice", function()
        if ns.PetsSyncCommand then ns.PetsSyncCommand("practice") end
    end, "Battle team & practice", "Pick your team of 3, then practice against a random computer team or take on a boss (Milktea, Mecha-Uggo, King Gloop). Needs the Ugly Pets Pack. "
        .. "To battle a friend who runs UglyUI: right-click them, or target them and type |cffffd200/upets battle|r.")
    PushButton(s3, R, -4, 206, "UglyUI players seen", function()
        if ns.PetsSyncCommand then ns.PetsSyncCommand("who") end
    end, "UglyUI players seen", "Lists the UglyUI players who said hi this session (guild, group, or someone you targeted) and their pets. "
        .. "Their pets show next to their friendly nameplates. |cffffd200/upets others|r turns that off.")
    PushButton(s3, L, -32, 206, "Find a battle", function() if ns.ShowBoard then ns.ShowBoard("battle", nil, true) end end,
        "Find a battle", "Everyone who's looking for a pet battle right now, anywhere in the world. Put yourself on the list too. Also |cffffd200/upets find|r.")
    -- UglyUI players who have the Ugly Pets Pack and can battle (they say hi in guild / group / when targeted)
    Heading(s3, L, -70, "Players you can battle")
    local by = -70
    local brows = {}
    for i = 1, 16 do
        local x, row = (i % 2 == 1) and L or R, math.floor((i - 1) / 2)
        local fs = s3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", x, by - 24 - row * 26) fs:SetWidth(160) fs:SetJustifyH("LEFT") fs:SetWordWrap(false)
        local b = CreateFrame("Button", nil, s3, "UIPanelButtonTemplate")
        b:SetSize(64, 20) b:SetPoint("TOPLEFT", x + 166, by - 20 - row * 26) b:SetText("Battle")
        b:SetScript("OnClick", function(self) if self.who and ns.PetsSyncCommand then ns.PetsSyncCommand("battle", self.who) end end)
        brows[i] = { fs = fs, b = b }
    end
    local bnote = s3:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bnote:SetPoint("TOPLEFT", L, by - 24) bnote:SetWidth(480) bnote:SetJustifyH("LEFT")
    widgets[#widgets + 1] = { Refresh = function()
        local plist = {}
        for who, u in pairs(ns.PetsUsers or {}) do if u.pack then plist[#plist + 1] = { who = who, u = u } end end
        table.sort(plist, function(a, b) return a.who < b.who end)
        local max = #brows
        for i, r in ipairs(brows) do
            local e = plist[i]
            if e and ns.PETS_PACK then
                local def = ns.PETS_BY_KEY and ns.PETS_BY_KEY[e.u.pet]
                r.fs:SetText(e.who .. " |cff999999- " .. (def and def.name or e.u.pet) .. "|r")
                r.b.who = e.u.sender or e.who
                r.fs:Show() r.b:Show()
            else r.fs:Hide() r.b:Hide() end
        end
        if not ns.PETS_PACK then bnote:SetText("Pet battles need the Ugly Pets Pack addon (both players).") bnote:Show()
        elseif #plist == 0 then bnote:SetText("Nobody yet. UglyUI players with the pack show up here when they're in your guild or group, or when you target them.") bnote:Show()
        elseif #plist > max then bnote:Hide() brows[max].fs:SetText(("+%d more - /upets who"):format(#plist - max + 1)) brows[max].b:Hide()
        else bnote:Hide() end
    end }

    ShowTab(petsTab)
end }

PAGES[#PAGES + 1] = { "Games", function(p)
    Heading(p, L, -6, "Games")
    Note(p, L, -24, "Little games for raid breaks and long flights. They pause by themselves the moment combat starts, "
        .. "and never take your keys in a fight. Also |cffffd200/ugames|r.")
    PushButton(p, L, -60, 206, "Blackrock Lava Run", function() if ns.ShowGames then ns.ShowGames("lava") end end,
        "Play", "Your character runs through a lava cave: jump the pits, fire jets and falling rocks, grab the coins.")
    PushButton(p, L, -88, 206, "Teldrassil Treetops", function() if ns.ShowGames then ns.ShowGames("tree") end end,
        "Play", "Hop the gaps between the branches, past thorns, wisps and owls.")
    Checkbox(p, L, -122, "Star as my character", "games.model", "Off = a simple icon runs instead of a 3D model of you.")
    Heading(p, R, -60, "Best scores")
    local fs = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", R, -80)
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(4)
    Dynamic(fs, function()
        local G = ns.GetDB().games
        if not G then return "Turn on Games in Modules (then restart WoW)." end
        local out = {}
        for _, k in ipairs({ "lava", "tree" }) do
            local w = ns.GAME_WORLDS and ns.GAME_WORLDS[k]
            out[#out + 1] = ("%s: |cffffd200%d|r  |cff888888(%d runs)|r"):format(w and w.short or k, G.best[k] or 0, G.runs[k] or 0)
        end
        return table.concat(out, "\n")
    end)
    PushButton(p, R, -130, 206, "Reset best scores", function()
        local G = ns.GetDB().games
        if G then wipe(G.best) wipe(G.runs) end
    end, "Reset", "Forget your best scores and run counts.")
end }

PAGES[#PAGES + 1] = { "Rotation", function(p)
    Heading(p, L, -6, "Rotation helper")
    Note(p, L, -24, "Looks at your spec, level, the spells you know and what your trainer has waiting, and shows what to press "
        .. "when leveling, in a group and against lots of enemies - plus how it changes once you train. It writes the macros "
        .. "for it too, and can put the whole rotation on your bars. All classes. Also |cffffd200/urot|r.")
    PushButton(p, L, -76, 206, "Open the rotation helper", function() if ns.ShowRotation then ns.ShowRotation() end end,
        "Open", "Your rotation, what to train, and your macros.")
    Checkbox(p, L, -108, "Keep my macros up to date", "rotation.autoUpdate",
        "When you learn a spell, change spec or swap weapons, the rotation macros you've made are rewritten to match (never in combat).")
    local specs = { "Auto" }
    local R = ns.ROTATIONS and ns.ROTATIONS[select(2, UnitClass("player"))]
    if R then
        local names = {}
        for name in pairs(R.specs) do names[#names + 1] = name end
        table.sort(names)
        for _, n in ipairs(names) do specs[#specs + 1] = n end
    end
    Choice(p, L, -138, 206, "Spec", "rotation.spec", specs,
        "Auto = the tree with the most talent points. Pick one to see another spec's rotation.")
    Note(p, L, -178, "Trainer prices show up once you've opened your class trainer with the Gold farming module on. "
        .. "Macros are saved as character macros named 'U ...'. Spell names have no rank, so new ranks are used automatically.")
end }

PAGES[#PAGES + 1] = { "Controller", function(p)
    Heading(p, L, -6, "Controller bar")
    Checkbox(p, L, -24, "Show controller bar", "showPad", "The D-pad and face-button diamonds.")
    Checkbox(p, L, -48, "Fade out of combat", "fadePad", "Fade this bar out of combat (opacity set on the General tab).")
    Choice(p, L, -78, 206, "Shape", "padShape", ns.BUTTON_SHAPES, "Shape of the controller buttons.")
    Stepper(p, L, -106, "Scale", "padScale", 0.05, 0.4, 2.5, "%.2f", "Size of the controller bar.")
    Stepper(p, L, -132, "Spacing", "padSpacing", 1, -8, 30, nil, "Extra space between buttons and between the two clusters.")

    Heading(p, R, -6, "Trigger layers")
    Checkbox(p, R, -24, "LT layer", "padLayers.lt", "Holding your LT key swaps the bar to the LT layer. Off = that key does nothing to this bar.")
    Checkbox(p, R, -48, "RT layer", "padLayers.rt", "Holding your RT key swaps the bar to the RT layer.")
    Checkbox(p, R, -72, "LT + RT layer", "padLayers.both", "Holding both keys swaps to the LT+RT layer.")
    Action(p, R, -102, 206, function() return "LT key: " .. DB().modLT end,
        function() DB().modLT = NextMod(DB().modLT, DB().modRT) end,
        "LT key", "The keyboard modifier that acts as the left trigger. Click to cycle Shift / Ctrl / Alt.")
    Action(p, R, -128, 206, function() return "RT key: " .. DB().modRT end,
        function() DB().modRT = NextMod(DB().modRT, DB().modLT) end,
        "RT key", "The keyboard modifier that acts as the right trigger. Note Ctrl/Alt are also used by the mouse bar.")
    Action(p, R, -154, 206, function()
        return "Next set: " .. (DB().setNextKey ~= "" and DB().setNextKey or "none")
    end, function() ns.EnterBindMode({ kind = "setnext" }) end,
        "Next set key", "Click, then press a key (or controller button) to cycle to the next of the 3 bar sets.")
    Action(p, R, -180, 206, function()
        return "Prev set: " .. (DB().setPrevKey ~= "" and DB().setPrevKey or "none")
    end, function() ns.EnterBindMode({ kind = "setprev" }) end,
        "Previous set key", "Click, then press a key to cycle back to the previous bar set.")

    Heading(p, L, -214, "Blizzard controller UI")
    Checkbox(p, L, -232, "Override Blizzard's controller UI", "overrideGamepad",
        "Hides Blizzard's controller action bar and binds your controller to this addon instead, so every button - "
        .. "including unmodified face buttons - is yours. Triggers become your LT/RT layer keys.")
    Checkbox(p, L, -256, "A jumps when its slot is empty", "jumpOnEmptyA",
        "With the override on: A (base layer) is Jump until you put something in its slot.")
    Checkbox(p, L, -280, "Hide this bar when controller UI is on", "autoHide",
        "Without the override: hide this addon's controller bar while Blizzard's controller UI is active. "
        .. "If your bar vanished for no reason, turn this off - the game can report the controller UI as on even when it isn't.")
    if ns.PLAYER_CLASS == "ROGUE" then
        Checkbox(p, R, -214, "Stealth layer", "stealthPage",
            "While you're stealthed (and not holding a trigger key) the bar switches to a stealth layer that uses slots 73-80 - "
            .. "the same slots as Blizzard's rogue stealth bar, so Ambush, Cheap Shot and friends you already put there show up.")
    end
    PushButton(p, L, -310, 206, "Detect controller UI slots", function() ns.Detect() end,
        "Detect", "Scans Blizzard's controller UI and saves a report (after /reload) so the slot mapping can be matched exactly.")
end }

PAGES[#PAGES + 1] = { "Mouse", function(p)
    Heading(p, L, -6, "Mouse bar")
    Checkbox(p, L, -24, "Show mouse bar", "showMouse", "Wheel up / middle click / wheel down buttons. They take over those mouse inputs while shown.")
    Checkbox(p, L, -48, "Fade out of combat", "fadeMouse", "Fade this bar out of combat (opacity set on the General tab).")
    Stepper(p, L, -78, "Scale", "mouseScale", 0.05, 0.4, 2.5, "%.2f", "Size of the mouse bar.")
    Stepper(p, L, -104, "Spacing", "mouseSpacing", 1, -2, 30, nil, "Extra space between buttons and columns.")
    Choice(p, L, -134, 206, "Wheel buttons", "mouseStyle", ns.WHEEL_STYLES, "Shape of the wheel up / wheel down buttons.")
    Choice(p, L, -160, 206, "Middle buttons", "midShape", ns.BUTTON_SHAPES, "Shape of the middle-click buttons.")

    Heading(p, R, -6, "Modifier sets")
    Checkbox(p, R, -24, "Plain (no modifier)", "mouseSets.plain", "The top/middle column: plain wheel up, middle click, wheel down.")
    Checkbox(p, R, -48, "Ctrl set", "mouseSets.ctrl", "Lower-left column: Ctrl + wheel / middle click. Off = Ctrl+wheel goes back to normal.")
    Checkbox(p, R, -72, "Alt set", "mouseSets.alt", "Lower-right column: Alt + wheel / middle click.")
    Checkbox(p, R, -96, "Ctrl+Alt set", "mouseSets.ctrlalt", "Bottom column: Ctrl+Alt + wheel / middle click.")
    Note(p, R, -128, "Turning a set off hides it and gives those mouse inputs back to the game (e.g. plain wheel = camera zoom).")
end }

PAGES[#PAGES + 1] = { "Touchpad", function(p)
    Heading(p, L, -6, "Touchpad UI")
    Checkbox(p, L, -24, "Show touchpad UI", "touch.show",
        "Touchscreen layout: a movement stick bottom-left and a camera stick bottom-right, each with a clump "
        .. "of action buttons on its inner side.")
    Checkbox(p, L, -48, "Movement stick", "touch.moveStick",
        "Hold a wedge to walk forward/back or strafe; let go to stop. The middle jumps.")
    Checkbox(p, L, -72, "Camera stick", "touch.cameraStick",
        "Press and drag on it to look around (like a phone game). Scroll on it, or use the +/- buttons, to zoom.")
    Checkbox(p, L, -96, "Invert camera up/down", "touch.invertPitch", "Flip the camera stick's up/down direction.")
    Checkbox(p, L, -120, "Tap the world to walk there", "touch.clickToMove",
        "Turns on Blizzard's Click-to-Move while the touchpad is shown: tap the ground to walk to it. Restored when you turn it off.")
    Checkbox(p, L, -144, "Fade out of combat", "touch.fade", "Fade the touchpad out of combat.")
    Choice(p, L, -174, 206, "Button shape", "touch.arcShape", ns.BUTTON_SHAPES, "Shape of the touch action buttons.")

    Stepper(p, R, -24, "Buttons per side", "touch.perSide", 1, 0, 10, nil,
        "Action buttons next to each stick. The first 6 per side use their own slots (85-96). "
        .. "Buttons 7-10 use slots 73-80, which controller Set 3 also uses.")
    Stepper(p, R, -50, "Button size", "touch.btnSize", 2, 30, 80, nil, "Size of the touch action buttons.")
    Stepper(p, R, -76, "Stick size", "touch.stickSize", 5, 40, 140, nil, "Radius of the two sticks.")
    Stepper(p, R, -102, "Spacing", "touch.spacing", 1, -10, 40, nil, "Space between the stick and its buttons.")
    Stepper(p, R, -128, "Camera speed", "touch.cameraSpeed", 0.1, 0.1, 3, "%.1f", "How fast the camera stick turns the view.")
    Stepper(p, R, -154, "Scale", "touch.scale", 0.05, 0.4, 2.5, "%.2f", "Size of both sides.")

    Note(p, L, -210, "Drag spells onto the touch buttons like any bar (unlock the bars, or hold Alt).\n\n"
        .. "How the movement stick works: WoW doesn't let addons move your character directly, so while your finger "
        .. "is on a wedge, a tap is bound to that movement key, and lifting your finger releases it.\n\n"
        .. "Windows tip: turn off 'Press and hold to right-click' (Settings > Bluetooth & devices > Touch / Pen) "
        .. "so holding a wedge isn't turned into a right-click.")
end }

PAGES[#PAGES + 1] = { "Style", function(p)
    Heading(p, L, -6, "Border")
    Stepper(p, L, -24, "Thickness", "borderSize", 1, 0, 8, nil, "Border width on every button, unit frame and the minimap.")
    Choice(p, L, -52, 206, "Color", "borderColor", ns.BORDER_COLORS, "Border color everywhere. 'Class' uses your class color.")
    Stepper(p, L, -80, "Opacity", "borderAlpha", 0.05, 0, 1, "%.2f", "How solid the borders are.")
    Stepper(p, L, -106, "Icon padding", "iconInset", 1, 0, 8, nil, "Gap between the border and the spell icon.")

    Heading(p, R, -6, "Underlay art")
    Choice(p, R, -24, 206, "Underlay", "underlay", ns.UNDERLAYS,
        "Art behind the buttons. Discs = solid plates behind each cluster/column. Shadow = soft dark shadow. "
        .. "Glow = soft glow in your border color. Panel = one rounded panel behind each whole bar.")
    Stepper(p, R, -52, "Underlay opacity", "underlayAlpha", 0.05, 0.05, 1, "%.2f", "How strong the underlay art is.")
    Note(p, L, -150, "Shapes for each bar are on the Controller, Mouse and Touchpad tabs.")
end }

PAGES[#PAGES + 1] = { "Unit Frames", function(p)
    Heading(p, L, -6, "Player / target frames")
    Checkbox(p, L, -24, "Use UglyUI unit frames", "frames.enabled",
        "Player, target, target-of-target and party frames drawn in the same style as your buttons (shape, border color).")
    Checkbox(p, L, -48, "Hide Blizzard unit frames", "frames.hideBlizzard", "Hide the default player and target frames - even with UglyUI's frames off, so you can have none at all.")
    Checkbox(p, L, -72, "Target frame", "frames.showTarget", "Show the target frame.")
    Checkbox(p, L, -96, "Target of target", "frames.showToT", "Show a small target-of-target frame.")
    Stepper(p, L, -126, "Scale", "frames.scale", 0.05, 0.5, 2.5, "%.2f", "Size of the player / target frames.")
    Stepper(p, L, -152, "Bar width", "frames.barWidth", 10, 80, 300, nil, "Width of the health/power bars.")
    Stepper(p, L, -178, "Bar height", "frames.barHeight", 1, 10, 32, nil,
        "Height of the health bar (the power bar is a bit smaller). Taller bars fit bigger numbers.")
    Checkbox(p, L, -204, "Combo points", "frames.comboPoints", "Rogues (and cat-form druids): combo point pips under your player frame.")

    Heading(p, L, -240, "Party frames")
    Checkbox(p, L, -258, "Party frames", "frames.showParty", "Your party members in the UglyUI style, stacked in a column.")
    Checkbox(p, L, -282, "Hide Blizzard party frames", "frames.hideBlizzardParty",
        "Hide WoW's own party frames (both the classic and the raid-style ones) while UglyUI's are on.")
    Stepper(p, L, -310, "Party scale", "frames.partyScale", 0.05, 0.5, 2.5, "%.2f", "Size of the party frames.")
    Choice(p, L, -340, 206, "Party layout", "frames.partyLayout", { "column", "row" },
        "Column = stacked. Row = side by side. This only changes how they line up: the two buttons below move them.")
    Checkbox(p, L, -368, "Show party frames to place them", "frames.partyPreview",
        "Keeps the party frames up even when you're not in a group, so you can see and drag them (unlock the bars to drag). "
        .. "Turn it off when they're where you want them.")
    PushButton(p, L, -398, 206, "Party under me", function()
        local F = ns.GetDB().frames
        if F.partyLayout ~= "row" then F.partySide = { unpack(F.partyPoint) } end   -- so "on the side" goes back to your spot
        F.partyLayout = "row"
        F.partyPoint = { "TOP", "CENTER", 0, -120 }
        F.showParty = true
        ns.SafeApply()
        ns.P("party frames: in a row under your character. Unlock the bars to nudge them.")
    end, "Party under me", "Puts the party frames in a row, centered just below your character, so you can heal without looking away.")
    PushButton(p, L, -428, 206, "Party on the side", function()
        local F = ns.GetDB().frames
        F.partyLayout = "column"
        F.partyPoint = F.partySide and { unpack(F.partySide) } or { "TOPLEFT", "TOPLEFT", 24, -150 }
        F.showParty = true
        ns.SafeApply()
        ns.P("party frames: stacked on the side again. Unlock the bars to nudge them.")
    end, "Party on the side", "Stacks the party frames down the left side of the screen again (or wherever you had them before 'Party under me').")

    Heading(p, R, -6, "Look")
    Choice(p, R, -24, 206, "Portrait shape", "frames.portraitShape", ns.BUTTON_SHAPES, "Shape of the portraits.")
    Choice(p, R, -52, 206, "Health color", "frames.healthColor", ns.HEALTH_COLORS or { "gradient", "class", "green", "border" },
        "Gradient = green when full, yellow at half, red when low (easiest to read at a glance). "
        .. "Class = class color for players and red/yellow/green by reaction for NPCs. Border = your border color.")
    Choice(p, R, -80, 206, "Health text", "frames.text", ns.TEXT_MODES, "What to write on the health bar. Both = number and percent.")
    Choice(p, R, -108, 206, "Power text", "frames.powerText", ns.TEXT_MODES, "What to write on the mana / energy / rage bar (needs bar height 14+).")
    Choice(p, R, -136, 206, "Bar background", "frames.barBack", ns.BAR_BACKS or { "grey", "dark", "tinted" },
        "What the empty part of a bar looks like. Grey = clearly different from any fill color (easiest to read). "
        .. "Dark = near black. Tinted = a dim shade of the bar's own color.")
    Checkbox(p, R, -164, "Mark elite and rare targets", "frames.rankMark",
        "Elite targets get a gold portrait ring, \"31+\" and ELITE over the portrait; rares silver-blue, rare elites purple, bosses red.")
    Note(p, R, -196, "Your portrait ring pulses red when you drop under 25% health.\n\n"
        .. "Unlock the bars (General tab) to drag the frames - the target and party frames stay visible while unlocked so you can place them. "
        .. "Left-click a frame to target, right-click for the unit menu.")
end }

PAGES[#PAGES + 1] = { "Minimap", function(p)
    Heading(p, L, -6, "Minimap style")
    Checkbox(p, L, -24, "Style the minimap", "mmap.enabled", "Reshape the minimap and give it a border that matches your buttons.")
    Choice(p, L, -54, 206, "Shape", "mmap.shape", ns.BUTTON_SHAPES, "Shape of the minimap itself.")
    Checkbox(p, L, -82, "Border", "mmap.border", "Border ring in your border color/thickness (Style tab).")
    Checkbox(p, L, -106, "Glow", "mmap.glow", "Soft glow behind the minimap in your border color.")
    Checkbox(p, L, -130, "Hide clutter", "mmap.hideClutter", "Hide the default minimap border art and zoom buttons.")
    Checkbox(p, L, -154, "Mouse wheel zoom", "mmap.wheelZoom", "Scroll over the minimap to zoom in and out.")
    Checkbox(p, L, -222, "Hide the minimap", "mmap.hide", "No minimap at all (the whole minimap area, clock and buttons on it included). Works with the styling off too.")
    Stepper(p, L, -184, "Scale", "mmap.scale", 0.05, 0.5, 2, "%.2f", "Size of the minimap.")
    Note(p, R, -24, "Want the other minimap buttons out of the way? Turn on the Minimap button drawer module.")
    Heading(p, R, -58, "Map overlay")
    local n = Note(p, R, -76, "Like the old Diablo automap: a big see-through map over the middle of the screen. "
        .. "Clicks go through it. Press the key again (or /umap) to put it back.")
    n:SetPoint("RIGHT", p, "RIGHT", -12, 0)
    Checkbox(p, R, -118, "Overlay on", "mmap.overlay", "Show the big see-through map now.")
    Checkbox(p, R, -142, "Turns with you", "mmap.overlayRotate",
        "The map rotates so up is the way you're facing - the same way the waypoint arrow points. Off: north is up.")
    Checkbox(p, R, -166, "On by itself in dungeons", "mmap.overlayAuto", "Comes up when you enter a dungeon or raid and goes away when you leave.")
    TextBox(p, R, -196, 120, "mmap.overlayKey", "Overlay key",
        "Key that flips the overlay, e.g. CTRL-M, SHIFT-TAB or F5. Press Enter to apply. Leave empty for no key (use /umap).")
    Choice(p, R, -226, 206, "Shape", "mmap.overlayShape", ns.BUTTON_SHAPES or { "circle", "square" }, "Shape of the overlay.")
    Slider(p, R, -256, "Size", "mmap.overlaySize", 0.05, 0.3, 1.2, "%.2f", "How much of the screen height it covers.")
    Slider(p, R, -296, "See-through", "mmap.overlayAlpha", 0.05, 0.05, 1, "%.2f", "0.05 = barely there, 1 = solid.")
    Slider(p, R, -336, "See-through in fights", "mmap.overlayCombatAlpha", 0.05, 0, 1, "%.2f",
        "How solid it is while you're fighting. 0 = gone while you fight.")
    Slider(p, R, -376, "Zoom", "mmap.overlayZoom", 1, 0, 5, nil, "0 = zoomed all the way out, 5 = all the way in.")
    Stepper(p, R, -418, "Left / right", "mmap.overlayX", 10, -800, 800, nil, "Move it left or right of the middle of the screen.")
    Stepper(p, R, -444, "Up / down", "mmap.overlayY", 10, -400, 400, nil, "Move it above or below the middle of the screen.")
end }

PAGES[#PAGES + 1] = { "Graphics", function(p)
    Heading(p, L, -6, "Graphics preset")
    local presets = {
        { "potato",   "Potato",   "Everything on the lowest. Best frame rate - for big fights, crowded cities or an old laptop." },
        { "balanced", "Balanced", "Middle of the road: decent looks, steady frame rate." },
        { "superb",   "Superb",   "Everything turned up. Pretty, but heavy." },
        { "auto",     "Auto",     "Watches your frame rate: steps the graphics down when it drops under your target and back up "
            .. "when there's room (after 30 seconds of it). Only changes out of combat, so fights never hitch." },
        { "mine",     "My own settings", "Puts back the graphics you had before UglyUI changed anything." },
    }
    for i, e in ipairs(presets) do
        local key, name = e[1], e[2]
        Action(p, L, -24 - (i - 1) * 28, 206, function()
            local on = Get("graphics.preset") == key
            return on and ("|cff55ff55> " .. name .. " <|r") or name
        end, function() if ns.GraphicsSet then ns.GraphicsSet(key) end end, name, e[3])
    end
    local status = Note(p, L, -172, "")
    status:ClearAllPoints()
    status:SetPoint("TOPLEFT", L, -172)
    status:SetWidth(230)
    local function St() return ns.GraphicsStatus and ns.GraphicsStatus() or "" end
    Dynamic(status, St)
    local live = CreateFrame("Frame", nil, p)
    local acc = 0
    live:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc > 1 then acc = 0; status:SetText(St()) end
    end)

    Heading(p, R, -6, "Auto")
    Slider(p, R, -30, "Target frame rate", "graphics.target", 5, 30, 144, nil,
        "The frame rate Auto tries to hold. If your game is capped (for example 60 with vertical sync), don't set this above the cap.")
    Checkbox(p, R, -82, "Tell me when it changes", "graphics.chat", "A chat line each time Auto steps the graphics up or down.")
    Checkbox(p, R, -106, "Raids & battlegrounds too", "graphics.raid",
        "The game keeps a separate set of graphics for raids and battlegrounds. Leave this on so the presets cover both.")
    PushButton(p, R, -136, 206, "Start Auto over", function() if ns.GraphicsReapply then ns.GraphicsReapply() end ns.SafeApply() end,
        "Start over", "Auto goes back to the middle (6/10) and finds its level again. With another preset picked, puts it back "
        .. "in case you changed settings in the game's own menu.")
    Note(p, R, -176, "UglyUI saves your own graphics the first time you pick a preset - 'My own settings' puts them back.\n\n"
        .. "Changes wait until you're out of combat.\n\n|cffffd200/ugfx potato|r, |cffffd200balanced|r, |cffffd200superb|r, "
        .. "|cffffd200auto|r or |cffffd200off|r work from chat or a macro.")
end }

PAGES[#PAGES + 1] = { "Viewport", function(p)
    Heading(p, L, -6, "Screen edge lighting")
    Checkbox(p, L, -24, "Enable", "viewport.enabled", "A subtle neon glow and/or line around the edges of your screen.")
    Choice(p, L, -54, 206, "Style", "viewport.style", ns.VIEWPORT_STYLES, "Glow = soft light fading inward. Line = thin neon edge. Both = both.")
    Choice(p, L, -80, 206, "Color", "viewport.color", ns.VIEWPORT_COLORS, "'Border' follows your button border color.")
    Stepper(p, L, -108, "Glow size", "viewport.glowSize", 5, 10, 300, nil, "How far the glow reaches into the screen.")
    Stepper(p, L, -134, "Line size", "viewport.lineSize", 1, 1, 8, nil, "Thickness of the neon edge line.")
    Stepper(p, L, -160, "Opacity", "viewport.alpha", 0.05, 0.05, 1, "%.2f", "Overall strength.")

    Checkbox(p, R, -24, "Pulse", "viewport.pulse", "Slow breathing pulse.")
    Checkbox(p, R, -48, "Lightning crackle", "viewport.crackle", "Every few seconds the neon line flickers like a spark.")
    Checkbox(p, R, -72, "Combat tint", "viewport.combatTint", "Edges shift toward red while you're in combat.")
    Checkbox(p, R, -96, "Low health warning", "viewport.lowHealth", "Edges pulse red when you drop under 35% health.")

    Heading(p, R, -130, "Edge art")
    Choice(p, R, -150, 206, "Art", "viewport.art", ns.EDGE_ART,
        "Static art on the screen edges and corners: lightning bolts, vines, flames, icicles, smoke or light rays. "
        .. "Themes set this for you.")
    Checkbox(p, R, -176, "Along the edges", "viewport.bolts", "Show the art along the top, bottom and side edges.")
    Checkbox(p, R, -200, "In the corners", "viewport.corners", "Show the art reaching in from the four corners.")
    Stepper(p, R, -228, "Bolts per edge", "viewport.boltCount", 1, 1, 4, nil, "Lightning only: how many bolts sit along each edge.")
    Stepper(p, R, -254, "Art size", "viewport.boltSize", 0.1, 0.4, 2.5, "%.1f", "Size of the edge and corner art.")
    Checkbox(p, R, -316, "Live auction price ticker", "viewport.liveTicker",
        "Wall Street art only: a tape along the bottom shows your real auction prices - how much each item moved since your "
        .. "previous scan - and your gold this session, instead of the made-up quotes. The candlestick chart moves to the top.")
    Stepper(p, R, -280, "Art opacity", "viewport.boltAlpha", 0.05, 0.05, 1, "%.2f",
        "How strong the art is. 'Lightning crackle' makes a random piece flash every few seconds.")
end }

PAGES[#PAGES + 1] = { "Ticker", function(p)
    Heading(p, L, -6, "Combat ticker")
    Checkbox(p, L, -24, "Enable ticker", "ticker.enabled",
        "A scrolling news-ticker strip showing what you actually cast - great for checking that macros fire what you expect.")
    Choice(p, L, -54, 206, "Position", "ticker.position", { "bottom", "top" }, "Screen edge the ticker sits on.")
    Stepper(p, L, -82, "Offset", "ticker.offset", 2, 0, 400, nil, "Distance from that screen edge.")
    Stepper(p, L, -108, "Height", "ticker.height", 1, 14, 40, nil, "Height of the strip.")
    Stepper(p, L, -134, "Font size", "ticker.fontSize", 1, 8, 24, nil, "Text size.")
    Stepper(p, L, -160, "Speed", "ticker.speed", 5, 20, 300, nil, "Scroll speed (it speeds up by itself when lots is happening).")
    Stepper(p, L, -186, "Background", "ticker.bgAlpha", 0.05, 0, 1, "%.2f", "Background opacity.")
    Choice(p, L, -214, 206, "Line color", "ticker.lineColor", ns.VIEWPORT_COLORS, "Color of the strip's edge lines and separators.")

    Heading(p, R, -6, "Show")
    Checkbox(p, R, -24, "Spells cast", "ticker.showCasts", "Every spell that successfully goes off.")
    Checkbox(p, R, -48, "Failed / interrupted casts", "ticker.showFailed",
        "Casts that failed or got interrupted (repeats within 1s are skipped). Uncheck to hide them.")
    Checkbox(p, R, -72, "Which button fired it", "ticker.showSource",
        "Prefix with the input that triggered the cast, e.g. [Ctrl + Wheel Up]. Works for this addon's buttons.")
    Checkbox(p, R, -96, "Hide 'Auto Attack' casts", "ticker.ignoreAuto", "Skip the Auto Attack / Shoot entry when you start attacking.")
    Checkbox(p, R, -120, "Auto attack on / off", "ticker.showAutoToggle", "Show when auto attack starts and stops.")
    Checkbox(p, R, -144, "Melee swings", "ticker.showSwings", "Your auto-attack swings landing on your target, with damage and crits.")
    Checkbox(p, R, -168, "All hits on your target", "ticker.showTargetHits",
        "Every hit your target takes (spells too). Note: in groups this includes other players' hits.")
    Checkbox(p, R, -192, "Heals on you", "ticker.showHealsTaken", "Heals landing on you.")
    Checkbox(p, R, -216, "Icons", "ticker.showIcons", "Spell icons next to each entry.")
    Checkbox(p, L, -244, "Timestamps", "ticker.showTime", "Clock time on each entry.")
    Checkbox(p, L, -268, "Pause on mouseover", "ticker.pauseHover", "Hover the ticker to freeze it so you can read it.")
    PushButton(p, R, -248, 206, "Send test messages", function() ns.TickerTest() end,
        "Test", "Pushes a few sample entries so you can see the style.")
end }

PAGES[#PAGES + 1] = { "XP Bar", function(p)
    Heading(p, L, -6, "Lightning XP bar")
    Checkbox(p, L, -24, "Enable", "xp.enabled",
        "An energy tube you fill up as you earn XP: glowing fill, lightning crawling through it, a crackling spark at "
        .. "the front, rested XP as a dim charge ahead, and a surge flash when you gain XP. At max level it shows your watched reputation.")
    Checkbox(p, L, -48, "Hide Blizzard XP bar", "xp.hideBlizzard", "Hide the default experience/reputation bars while this is on.")
    Checkbox(p, L, -72, "Full screen width", "xp.fullWidth", "Stretch across the whole screen (height still follows where you drag it).")
    Stepper(p, L, -102, "Width", "xp.width", 20, 200, 2000, nil, "Bar width when not full screen width.")
    Stepper(p, L, -128, "Height", "xp.height", 1, 6, 40, nil, "Bar thickness.")
    Stepper(p, L, -154, "Segments", "xp.segments", 1, 1, 20, nil, "Tick marks dividing the bar (10 = every 10%).")
    Choice(p, L, -184, 206, "Energy color", "xp.color", ns.VIEWPORT_COLORS, "Color of the energy fill. 'Border' follows your theme color.")
    Choice(p, L, -210, 206, "Rested color", "xp.restedColor", ns.VIEWPORT_COLORS, "Color of the rested XP charge.")

    Heading(p, R, -6, "Effects")
    Checkbox(p, R, -24, "Art in the fill", "xp.lightning", "Animated art crawling through the filled part (lightning, flames, vines...).")
    Checkbox(p, R, -48, "Leading spark", "xp.spark", "A crackling spark at the front edge of the fill.")
    Checkbox(p, R, -72, "Animate", "xp.animate", "Pulsing energy, moving lightning, and the fill sliding up smoothly as you gain XP.")
    Choice(p, R, -102, 206, "Text", "xp.text", ns.XP_TEXT, "Full = current / needed (percent) plus rested. Percent = just the percent.")
    Checkbox(p, R, -130, "Text only on mouseover", "xp.textOnHover", "Keep the bar clean and show numbers when you hover it.")
    Choice(p, R, -160, 206, "Fill art", "xp.art", ns.EDGE_ART, "Which art crawls through the fill. Themes set this for you.")
    Note(p, L, -250, "Unlock the bars (General tab) to drag the XP bar where you want it.")
end }

TextBox = function(parent, x, y, w, path, label, tip)   -- declared above the pages that use it
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(w, 22)
    box:SetPoint("TOPLEFT", x, y)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    Frame1px(box)
    local function Commit(self)
        Set(path, self:GetText())
        self:ClearFocus()
        ns.SafeApply()
    end
    box:SetScript("OnEnterPressed", Commit)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() ns.RefreshConfig() end)
    box:SetScript("OnEditFocusLost", function(self) if self.dirty then Commit(self) end end)
    box:SetScript("OnTextChanged", function(self, user) if user then self.dirty = true end end)
    Tip(box, label, tip)
    box.Refresh = function(self) if not self:HasFocus() then self:SetText(Get(path) or "") self.dirty = false end end
    widgets[#widgets + 1] = box
    return box
end

PAGES[#PAGES + 1] = { "Macros", function(p)
    Heading(p, L, -6, "Macro sequence editor")
    local seqBtn = PushButton(p, L, -26, 250, "", function(_, btn)
        local m = ns.MacroDB()
        local d = (btn == "RightButton") and -1 or 1
        m.current = (m.current - 1 + d) % #m.list + 1
        ns.RefreshConfig()
    end, "Sequence", "Left-click: next sequence.  Right-click: previous.")
    seqBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    widgets[#widgets + 1] = { Refresh = function()
        local m = ns.MacroDB()
        seqBtn:SetText(("Sequence %d/%d:  %s"):format(m.current, #m.list, m.list[m.current].name or "?"))
    end }
    PushButton(p, L + 258, -26, 70, "New", function() ns.NewSequence() ns.RefreshConfig() end,
        "New sequence", "Start a new, empty sequence.")
    PushButton(p, L + 334, -26, 70, "Delete", function() ns.DeleteSequence() ns.RefreshConfig() end,
        "Delete sequence", "Delete this sequence from the editor (the WoW macro it saved is left alone).")
    PushButton(p, L + 410, -26, 45, "Share", function()
        ns.ShowCopyBox("Copy this macro sequence string (Ctrl+C):", ns.ExportString("M", ns.CurrentSequence()))
    end, "Share", "Export this sequence as a string a friend can import (Profiles tab > Import, or the Import button here).")
    PushButton(p, L + 461, -26, 50, "Import", function()
        ns.ShowCopyBox("Paste a macro sequence string (Ctrl+V), then Import:", "", ns.ImportString)
    end, "Import", "Paste a shared macro sequence string.")

    local name = CreateFrame("EditBox", nil, p)
    name:SetSize(150, 22)
    name:SetPoint("TOPLEFT", L, -56)
    name:SetAutoFocus(false)
    name:SetMaxLetters(16)
    name:SetFontObject("GameFontHighlightSmall")
    name:SetTextInsets(6, 6, 0, 0)
    Frame1px(name)
    name:SetScript("OnTextChanged", function(self, user) if user then ns.CurrentSequence().name = self:GetText() end end)
    name:SetScript("OnEnterPressed", function(self) self:ClearFocus() ns.RefreshConfig() end)
    name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    Tip(name, "Macro name", "Up to 16 letters. This is the name of the WoW macro it saves as.")
    widgets[#widgets + 1] = { Refresh = function() if not name:HasFocus() then name:SetText(ns.CurrentSequence().name or "") end end }
    PushButton(p, L + 158, -56, 100, "Save macro", function() ns.SaveSequenceMacro(ns.CurrentSequence()) end,
        "Save macro", "Creates or updates a real WoW macro with this name (character-specific unless you untick that).")
    PushButton(p, L + 264, -56, 90, "Pick up", function() ns.PickupSequenceMacro(ns.CurrentSequence()) end,
        "Pick up", "Saves, then puts the macro on your cursor so you can drop it on any button.")
    PushButton(p, L + 360, -56, 140, "Put on a button...", function() ns.AssignSequenceMacro(ns.CurrentSequence()) end,
        "Put on a button", "Saves, then highlights every UglyUI button - click one to put the macro there.")

    -- the sequence "action bar"
    local slots = {}
    local dragFrom
    local function Seq() return ns.CurrentSequence() end
    local function Drop(self)
        local e = ns.CursorEntry()
        if not e then return end
        local s = Seq()
        if dragFrom and dragFrom.seq == s and GetTime() - dragFrom.t < 15 then
            table.remove(s.spells, dragFrom.i)
        end
        dragFrom = nil
        table.insert(s.spells, math.min(self.i, #s.spells + 1), e)
        while #s.spells > ns.MACRO_SLOTS do table.remove(s.spells) end
        ClearCursor()
        ns.RefreshConfig()
    end
    for i = 1, ns.MACRO_SLOTS do
        local b = CreateFrame("Button", nil, p)
        b.i = i
        b:SetSize(36, 36)
        b:SetPoint("TOPLEFT", L + (i - 1) * 41, -92)
        Frame1px(b, 0.9)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.num:SetPoint("TOPLEFT", 3, -2)
        b.num:SetText(i)
        local hl = Paint(b:CreateTexture(nil, "HIGHLIGHT"), "hl")
        hl:SetAllPoints()
        b:RegisterForClicks("AnyUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnReceiveDrag", Drop)
        b:SetScript("OnClick", function(self, btn)
            if GetCursorInfo() then Drop(self) return end
            if btn == "RightButton" and Seq().spells[self.i] then
                table.remove(Seq().spells, self.i)
                ns.RefreshConfig()
            end
        end)
        b:SetScript("OnDragStart", function(self)
            local e = Seq().spells[self.i]
            if e then dragFrom = { seq = Seq(), i = self.i, t = GetTime() } ns.PickupEntry(e) end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local e = Seq().spells[self.i]
            if e and e.kind == "item" then GameTooltip:SetItemByID(e.id)
            elseif e then GameTooltip:SetSpellByID(e.id)
            else GameTooltip:AddLine("Step " .. self.i, 1, 0.82, 0) GameTooltip:AddLine("Drag a spell or item here from your spellbook or bags.", 1, 1, 1, true) end
            if e then GameTooltip:AddLine("Drag to move  -  Right-click to remove", 0.6, 0.8, 1) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        slots[i] = b
    end
    widgets[#widgets + 1] = { Refresh = function()
        local s = Seq()
        for i, b in ipairs(slots) do
            local d = ns.EntryData(s.spells[i])
            b.icon:SetTexture(d and d.icon or nil)
            b.num:SetShown(not d)
        end
    end }
    Note(p, L, -134, "Drag spells from your spellbook (or items from your bags) onto the slots in the order you want them cast. "
        .. "Drop on a filled slot to insert before it.")

    -- options
    local C2, C3 = L + 170, L + 340
    Checkbox(p, L, -160, "#showtooltip", "seq.showtooltip", "Button shows the icon and tooltip of the spell that's next in the sequence.")
    Checkbox(p, L, -184, "/startattack", "seq.startattack", "Start auto attack on every press (melee/Enhancement).")
    Checkbox(p, L, -208, "Target nearest enemy", "seq.targetNearest", "If you have no living enemy targeted, grab the nearest one first (/targetenemy).")
    Checkbox(p, C2, -160, "/stopcasting first", "seq.stopcasting", "Cancels whatever you're casting so this press goes through immediately.")
    Checkbox(p, C2, -184, "Use trinket 1", "seq.trinket1", "Adds /use 13 - fires your top trinket whenever it's ready.")
    Checkbox(p, C2, -208, "Use trinket 2", "seq.trinket2", "Adds /use 14 - fires your bottom trinket whenever it's ready.")
    Checkbox(p, C3, -160, "Specific spell ranks", "seq.ranks", "Write e.g. Lightning Bolt(Rank 4) instead of always using your highest rank. Uses more characters.")
    Checkbox(p, C3, -184, "Character macro", "seq.perChar", "Save as a character-specific macro (off = shared by your whole account).")
    Checkbox(p, C3, -208, "Shift resets", "seq.resetShift", "Holding Shift while pressing restarts the sequence from step 1.")
    Choice(p, L, -238, 160, "Target", "seq.target", ns.MACRO_TARGETS,
        "Who the sequence casts on. Target / Mouseover then target / Enemies only / Self / Focus then target.")
    Checkbox(p, C2, -238, "Reset on new target", "seq.resetTarget", "Start over from step 1 when you change target.")
    Checkbox(p, C3, -238, "Reset after combat", "seq.resetCombat", "Start over from step 1 when combat ends.")
    Stepper(p, L, -266, "Reset after (sec)", "seq.resetSecs", 1, 0, 60, nil,
        "Start over if you haven't pressed the button for this many seconds. 0 = off.")

    -- plan
    Heading(p, L, -300, "Sequence plan")
    local count = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -302)
    local sf = CreateFrame("ScrollFrame", nil, p)
    sf:SetPoint("TOPLEFT", L, -320)
    sf:SetPoint("BOTTOMRIGHT", -12, 6)
    Frame1px(sf, 0.6)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(480, 10)
    sf:SetScrollChild(child)
    local text = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", 8, -6)
    text:SetWidth(470)
    text:SetJustifyH("LEFT")
    text:SetSpacing(3)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 30)))
    end)
    widgets[#widgets + 1] = { Refresh = function()
        local plan, len, nwarn = ns.AnalyzeSequence(ns.CurrentSequence())
        text:SetText(plan)
        child:SetHeight(text:GetStringHeight() + 14)
        local col = len > 255 and "|cffff5555" or (len > 220 and "|cffffcc00" or "|cff55ff55")
        count:SetText(("%s%d|r / 255 characters   %s"):format(col, len,
            nwarn > 0 and ("|cffff9999" .. nwarn .. " warning" .. (nwarn > 1 and "s" or "") .. "|r") or "|cff55ff55no warnings|r"))
    end }
end }

-- small cycle button: shows just the value (no "label:"), names from a display map
local function MiniChoice(parent, x, y, w, path, choices, names, tipTitle, tip)
    local b = PushButton(parent, x, y, w, "", function(_, mouse)
        local cur, idx = Get(path), 1
        for i, c in ipairs(choices) do if c == cur then idx = i end end
        local dir = (mouse == "RightButton") and -1 or 1
        Set(path, choices[(idx - 1 + dir) % #choices + 1])
        ns.SafeApply()
    end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.Refresh = function(self) local v = Get(path) self:SetText(names[v] or Pretty(v)) end
    Tip(b, tipTitle, (tip and (tip .. "\n\n") or "") .. "Left-click: next   Right-click: previous")
    widgets[#widgets + 1] = b
    return b
end

local CLICK_INPUTS = { "left", "right", "middle", "button4", "button5", "wheelup", "wheeldown", "key" }
local CLICK_INPUT_NAMES = { left = "Left click", right = "Right click", middle = "Middle click", button4 = "Button 4",
    button5 = "Button 5", wheelup = "Wheel up", wheeldown = "Wheel down", key = "Key (hover)" }
local CLICK_MODS = { "none", "shift", "ctrl", "alt" }
local CLICK_MOD_NAMES = { none = "-", shift = "Shift", ctrl = "Ctrl", alt = "Alt" }
local CLICK_ACTIONS = { "none", "target", "menu", "spell", "macro" }
local CLICK_ACTION_NAMES = { none = "Nothing", target = "Target", menu = "Unit menu", spell = "Cast spell", macro = "Macro" }

PAGES[#PAGES + 1] = { "Click Casting", function(p)
    Heading(p, L, -6, "Click casting on unit frames")
    Note(p, L, -24, "Choose what each click does on UglyUI's player, target and party frames - heal someone without "
        .. "targeting them first. 'Key (hover)', Wheel up and Wheel down work while your mouse is over a frame: type the key "
        .. "(like 1, Q or F) in the small box. Everything works in combat. Changes apply out of combat.")
    local y0 = -74
    local cols = { L, L + 104, L + 164, L + 214, L + 306, L + 336 }
    for i, h in ipairs({ "Input", "Mod", "Key", "Action", "Tgt", "Spell / macro" }) do
        local t = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t:SetPoint("TOPLEFT", cols[i] + 2, y0)
        t:SetText(h)
    end
    for i = 1, (ns.CLICK_ROWS or 10) do
        local y = y0 - 16 - (i - 1) * 26
        local base = "frames.clicks." .. i .. "."
        MiniChoice(p, cols[1], y, 100, base .. "input", CLICK_INPUTS, CLICK_INPUT_NAMES, "Input",
            "Which mouse button or key. Wheel and Key only fire while your mouse is over a frame.")
        MiniChoice(p, cols[2], y, 56, base .. "mod", CLICK_MODS, CLICK_MOD_NAMES, "Modifier",
            "Hold Shift, Ctrl or Alt with it. '-' = no modifier.")
        local kb = TextBox(p, cols[3], y, 46, base .. "key", "Key",
            "For 'Key (hover)': the key to press while hovering a frame, e.g. 1, Q, F or NUMPAD1. Leave empty otherwise.")
        kb:SetMaxLetters(16)
        MiniChoice(p, cols[4], y, 88, base .. "action", CLICK_ACTIONS, CLICK_ACTION_NAMES, "Action",
            "Target = target that unit. Unit menu = the right-click menu. Cast spell = cast on that unit. "
            .. "Macro = run a macro on it.")
        Checkbox(p, cols[5], y, "", base .. "tgt",
            "Also target that unit when you click (or press the key). Untick to cast on them without changing your target.")
        TextBox(p, cols[6], y, 184, base .. "value", "Spell or macro",
            "Cast spell: the spell name (highest rank is used, or e.g. Healing Wave(Rank 3)).\n"
            .. "Macro: the name of one of your macros, or macro text starting with / - write @unit for the frame's unit, "
            .. "e.g. /cast [@unit] Healing Wave. Use \\n for a new line. Press Enter to apply.")
    end
    local by = y0 - 16 - (ns.CLICK_ROWS or 10) * 26 - 8
    PushButton(p, L, by, 160, "Target + menu (default)", function() if ns.ApplyClickPreset then ns.ApplyClickPreset("basic") end end,
        "Default", "Left click targets, right click opens the unit menu. Replaces all rows.")
    PushButton(p, L + 168, by, 160, "Shaman healer setup", function() if ns.ApplyClickPreset then ns.ApplyClickPreset("shaman") end end,
        "Shaman healer setup", "Left: Healing Wave. Shift-left: Lesser Healing Wave. Ctrl-left: Chain Heal. Alt-left: target. "
        .. "Right: unit menu. Middle: Cure Poison. Shift-middle: Cure Disease. Spells you haven't learned yet just do nothing. "
        .. "Replaces all rows.")
    Note(p, L, by - 32, "Tip: your own [@mouseover] macros also work on these frames - hover a frame and press the macro's key.")
end }

PAGES[#PAGES + 1] = { "Bags", function(p)
    Heading(p, L, -6, "Bags")
    Note(p, L, -24, "All your bags in one window, opened with your normal bag key. Your bag slots sit across the top: "
        .. "drag a new bag onto one to equip it, hover one to light up its slots. Hover your gold to see every character's.")
    Checkbox(p, L, -62, "UglyUI bags", "bags.enabled", "Off = Blizzard's bags come back (after a /reload).")
    Checkbox(p, L, -86, "Show bag slots", "bags.showSlots", "The row of bag slots at the top (also the 'Bags' button on the window).")
    Stepper(p, L, -116, "Columns", "bags.columns", 1, 6, 24, nil, "How many slots wide the window is.")
    Stepper(p, L, -142, "Scale", "bags.scale", 0.05, 0.6, 1.6, "%.2f", "Size of the bag window.")
    Checkbox(p, R, -300, "Mark quest items", "bags.questIcons",
        "A yellow ! on items that start a quest, and a gold ? with a gold glow on quest items.")
    Heading(p, L, -176, "Almost-full warning")
    Checkbox(p, L, -196, "Warn when bags are almost full", "bags.warn",
        "A small warning in the lower right. Click it to open your bags, Shift+drag to move it.")
    Stepper(p, L, -226, "Warn at free slots", "bags.warnAt", 1, 0, 20, nil, "Show the warning when this many slots (or fewer) are left.")
    Heading(p, L, -262, "Junk you can toss")
    Checkbox(p, L, -282, "Mark junk to toss", "bags.trashIcons",
        "When your bags are nearly full, a copper coin on grey junk worth next to nothing - toss it when there's no time for a vendor. "
        .. "If nothing is that cheap, your cheapest grey item gets the coin.")
    Stepper(p, L, -312, "Show at free slots", "bags.trashAt", 1, 0, 20, nil, "Show the coins when this many bag slots (or fewer) are left.")
    Stepper(p, L, -338, "Worth up to (copper)", "bags.trashMax", 25, 0, 5000, nil,
        "Grey items whose whole stack sells for this much or less get the coin. 100 copper = 1 silver.")
    Checkbox(p, L, -364, "Also outgrown food and bandages", "bags.trashFood",
        "Food, drink and bandages 10 or more levels below you (and worth under 10 silver a stack) get the coin too.")
    Checkbox(p, L, -388, "V on soulbound downgrades", "bags.boundVendor",
        "A gold V (vendor it) on soulbound gear that's a downgrade for your spec - it can't go on the auction house. "
        .. "Gear in one of your equipment sets never gets it, so keep off-spec gear in a set.")
    PushButton(p, R, -62, 206, "Open bags", function() if ns.ShowBags then ns.ShowBags(true) end end, "Open", "Opens the bag window.")
    Note(p, R, -94, "Also: |cffffd200/ubags|r\n\nSearch dims everything that doesn't match. Sort uses the game's own sorting.\n\n"
        .. "Special bags (ammo, herb, soul bags...) don't count toward the almost-full warning.\n\n"
        .. "The bank still uses Blizzard's window for now. Bank badges and the 'Bank marked' button: see the Bank tab.")
end }

PAGES[#PAGES + 1] = { "Bank", function(p)
    Heading(p, L, -6, "Bank badges")
    Note(p, L, -24, "Open your bank and UglyUI's bag window marks things you could put away with a bank icon (hover one to see why). "
        .. "A 'Bank marked' button next to Sort moves them all into your bank in one click.")
    Checkbox(p, L, -62, "Mark things to bank", "bags.bankIcons",
        "While your bank is open, a bank icon on items you could put away, and the 'Bank marked' button. Needs UglyUI bags.")
    Heading(p, L, -98, "What counts")
    Checkbox(p, L, -116, "Recipes I can't use yet", "bags.bankRules.patterns", "Patterns and recipes for your professions that need more skill than you have.")
    Checkbox(p, L, -140, "Recipes for other professions", "bags.bankRules.otherProf", "Recipes for professions you don't have (often worth selling instead).")
    Checkbox(p, L, -164, "Gear for a later level", "bags.bankRules.later", "Gear you can't wear yet, or that's an upgrade for later.")
    Checkbox(p, L, -188, "Trade goods I don't use", "bags.bankRules.unusedMats",
        "Trade goods none of your recipes use (after the crafting helper has seen your profession once).")
    Checkbox(p, L, -212, "Soulbound gear, not an upgrade", "bags.bankRules.boundGear", "Soulbound gear that isn't better than what you wear - it can't go on the auction house.")
    Heading(p, L, -246, "Bank window")
    Checkbox(p, L, -266, "UglyUI bank window, with tabs", "bags.bankWindow",
        "Your bank opens in UglyUI's window instead of the game's, with tabs by item type: All, Gear, Consumables, Trade goods, "
        .. "Recipes, Quest and Other (empty ones hide). 'Game's bank' on it switches to the game's window for that visit - for buying "
        .. "bank slots or the warband bank.")
    Stepper(p, L, -292, "Columns", "bags.bankColumns", 1, 6, 24, nil, "How many slots wide the bank window is.")
    Heading(p, R, -6, "Never marked")
    Note(p, R, -24, "Your hearthstone, gathering and crafting tools, quest items, food, potions and other consumables, "
        .. "and trade goods your own recipes use.\n\n"
        .. "'Bank marked' moves items one at a time and stops if your bank is full or you close it.")
end }

PAGES[#PAGES + 1] = { "Vendors", function(p)
    Heading(p, L, -6, "At vendors")
    Checkbox(p, L, -24, "Sell gray junk at vendors", "treasurer.sellJunk", "Every gray item in your bags is sold when you open a vendor.")
    Checkbox(p, L, -48, "Auto repair at vendors", "treasurer.autoRepair",
        "Repairs all your gear whenever you open a vendor that can repair, and says what it cost in chat.")
    Checkbox(p, L, -72, "Vendor list at vendors", "treasurer.vendorList",
        "At a vendor, a list of everything marked V with a checkbox each, and a 'Sell all marked' button. Unchecked items stay unchecked next time.")
    Heading(p, L, -106, "Recent buys")
    Checkbox(p, L, -124, "Recent buys tab", "treasurer.recentList",
        "A 'Recent buys' tab on that panel: your last 20 purchases. At a vendor that sells one, click it to buy the same amount again "
        .. "(shift-click buys one batch). Right-click takes one off the list.")
    Checkbox(p, L, -148, "Recent buys at the auction house too", "treasurer.recentAH",
        "Beside the auction house window: what you bought there lately. Click one to find it in the Buy tab.")
    Checkbox(p, L, -172, "Never sell my tools", "treasurer.keepTools",
        "Mining picks, skinning knives, hammers, spanners, enchanting rods and fishing poles stay out of the Treasurer: no scanning, posting, mailing or vendor list, and no letter on them in your bags.")
    Heading(p, R, -6, "Shopping list (/ushop)")
    Checkbox(p, R, -24, "Pops up at vendors and auctions", "treasurer.shopAuto",
        "While something on your shopping list isn't bought yet, the list opens next to the vendor or auction house window. "
        .. "At the auction house a click brings the item up; at a vendor that sells it a click buys what's left.")
    Checkbox(p, R, -48, "Alt-click an item to add it", "treasurer.shopAlt",
        "Alt-click any item - in your bags, at a vendor, at the auction house, a link in chat - to put one on your shopping list. "
        .. "Mouse wheel over it in the list changes how many.")
    PushButton(p, R, -78, 206, "Open shopping list", function() if ns.ShopToggle then ns.ShopToggle(true) end end,
        "Shopping list", "Type items in (like '20 Heavy Leather'), Alt-click items anywhere, or send the crafting helper's 'Level to' list.")
end }

PAGES[#PAGES + 1] = { "Treasurer", function(p)
    Heading(p, L, -6, "Treasurer")
    Note(p, L, -24, "Open the auction house and a Treasurer panel shows up next to it: scan your bags, see what each item "
        .. "is worth at auction vs a vendor, and post the good stuff with one click per auction.")
    Checkbox(p, L, -62, "Treasurer", "treasurer.enabled", "Turn the whole thing on or off.")
    Checkbox(p, L, -86, "Auction price in tooltips", "treasurer.tooltip", "Adds the last scanned auction price (and how old it is) to item tooltips, or why there is none. The Vendor trash and Outliers scans go through the whole auction house and save every price they see.")
    Heading(p, R, -226, "Outliers (button at the auction house)")
    Stepper(p, R, -246, "Under the usual price by %", "treasurer.outlierPct", 5, 10, 90, nil,
        "An outlier is a listing at least this much cheaper than what the rest of that item usually goes for. "
        .. "The smallest flip profit to show is the button next to 'Scan my bags' while you look at outliers.")
    Stepper(p, R, -272, "Only items with this many up", "treasurer.outlierPosted", 1, 3, 50, nil,
        "Items need at least this many on the auction house, so there's a real 'usual price' to compare to.")
    Checkbox(p, R, -300, "Post through Blizzard's Sell tab", "treasurer.sellTab",
        "New auction house: 'Load next' puts the item in Blizzard's Sell tab with your price filled in, and you press its Post button. "
        .. "Off = UglyUI posts directly (on Forever that stops working after the first post).")
    Stepper(p, L, -140, "Undercut by (copper)", "treasurer.undercut", 1, 0, 100, nil,
        "How far under the cheapest listing your auctions go, per item.")
    Stepper(p, R, -330, "Seconds between posts", "treasurer.postGap", 0.5, 0.5, 60, "%.1f",
        "The auction house locks you out for a long while if you post (or search) too fast. Raise this if you still hit it.")
    Stepper(p, L, -166, "Auction if it beats vendor by %", "treasurer.minGain", 5, 0, 200, nil,
        "Only call something 'AUCTION' when it makes at least this much more than vendoring it (after the auction house's 5% cut).")
    Checkbox(p, L, -192, "Try items nobody's selling", "treasurer.tryEmpty",
        "Post items with no listings above vendor price. If one comes back unsold it tries cheaper next time (3x, 2x, 1.5x vendor), "
        .. "and after 3 misses it says vendor it. When one sells, that price is remembered.")
    Stepper(p, L, -218, "First try at x vendor", "treasurer.tryMult", 0.5, 1.5, 10, "%.1f", "Starting price for items nobody's selling.")
    Heading(p, L, -252, "Bank alt (mailbox)")
    Checkbox(p, L, -272, "Also mail trade goods my recipes don't use", "treasurer.sendTrade",
        "Besides what's worth auctioning, the mailbox button also sends cloth, herbs, ore and other trade goods none of your recipes need.")
    PushButton(p, L, -302, 206, "Pick a different bank alt", function()
        local t = ns.GetDB().treasurer
        if t and t.bankAlt then t.bankAlt[GetRealmName and GetRealmName() or ""] = nil end
        if t and type(t.home) == "table" then t.home[GetRealmName and GetRealmName() or ""] = nil end
        ns.P("next time you open a mailbox, pick your bank alt from the list.")
    end, "Bank alt", "Forget the bank alt for this realm; the mailbox will ask again.")
    Heading(p, L, -336, "Auction house window")
    Choice(p, L, -356, 206, "Treasurer shows as", "treasurer.dock", { "tab", "side" },
        "Tab = a Treasurer tab inside the auction house window, next to Buy / Sell / Auctions. Side = a panel beside the window.")
    Checkbox(p, L, -384, "Open on the Treasurer tab", "treasurer.openTab", "The auction house opens straight to the Treasurer tab (click Buy for Blizzard's view).")
    Checkbox(p, L, -432, "A / V / T letters on bag items", "treasurer.bagMarks",
        "After a bag scan at the auction house, a big letter on each item in your bags: A = auction it, V = vendor it, T = try it above vendor price. They come off after a day, until you scan again. Right-click an item in the Treasurer's list to pick for yourself; vendor and keep picks stay.")
    Checkbox(p, L, -408, "Theme the auction house", "treasurer.skinAH",
        "Dark backdrop, borders in your color and clean tabs on the auction house window. Turning it off fully needs a /reload.")
    Heading(p, R, -368, "Mailbox gold")
    Checkbox(p, R, -388, "Gold-in-the-mail bar", "treasurer.mailGold",
        "A bar over the mail window: all the gold waiting in your mail, how much came from auctions you sold, and how much you've taken.")
    Checkbox(p, R, -412, "Say it in chat", "treasurer.mailGoldChat", "One line in chat when the mailbox loads: 'mailbox: 152g waiting - 12 auctions sold for 140g'.")
    Checkbox(p, R, -436, "Take all gold button", "treasurer.mailTake", "A button on the bar that takes the gold out of every mail (C.O.D. mail is skipped, items stay put).")
    Heading(p, R, -462, "Writ Coin Pouch estimates (silver)")
    Stepper(p, R, -482, "Journeyman pouch", "treasurer.writPouchJ", 5, 0, 600, nil,
        "What you expect a Journeyman writ's Coin Pouch to hold, in silver. The writ list uses it for profit (pouch minus writ and item). Pouches pay up to 1 gold.")
    Stepper(p, R, -508, "Expert pouch", "treasurer.writPouchE", 5, 0, 600, nil,
        "What you expect an Expert writ's Coin Pouch to hold, in silver. Pouches pay up to 2 gold 50 silver.")
    Stepper(p, R, -534, "Artisan pouch", "treasurer.writPouchA", 5, 0, 1200, nil,
        "What you expect an Artisan writ's Coin Pouch to hold, in silver. Pouches pay up to 6 gold.")
    Note(p, R, -62, "How to use it:\n1. Open the auction house.\n2. Click |cffffd200Scan my bags|r (one search per item - a minute or less).\n"
        .. "3. Click |cffffd200Post next|r once per auction, or click any green AUCTION row.\n4. Vendor whatever's marked vendor.\n\n"
        .. "Prices are shared by all your characters and the crafting helper uses them for your materials. "
        .. "They count as old after a week - scan again every day or two.\n\nAlso: |cffffd200/uah|r reopens the panel at the auction house.")
end }

PAGES[#PAGES + 1] = { "Talents", function(p)
    Heading(p, L, -6, "Talents")
    Checkbox(p, L, -24, "UglyUI talents", "talents.enabled", "All three trees in one themed window, with a planner and a suggested next point.")
    Checkbox(p, L, -48, "Open instead of Blizzard's", "talents.replace", "Your talent key (N) opens this window. Off = Blizzard's window, with the suggested point glowing on it.")
    Checkbox(p, L, -72, "Suggest my next point", "talents.suggest", "The next point of your build glows and says NEXT.")
    Checkbox(p, L, -96, "Remind me to spend points", "talents.remind", "A chat line (with the suggestion) when you level up with points to spend.")
    Checkbox(p, L, -120, "Click twice to learn", "talents.confirm", "Talents cost gold to unlearn, so the first click only arms it.")
    PushButton(p, L, -152, 206, "Open talents", function() if ns.ToggleTalents then ns.ToggleTalents(true) end end,
        "Open", "Opens the talent window. Also: N, or /ugly talents.")
    Note(p, R, -24, "|cffffd200Planner|r: switch it on in the window, then left-click talents to plan points and right-click to take them back - "
        .. "nothing is spent. 'Learn plan' spends your free points on the plan in order.\n\n"
        .. "|cffffd200Builds|r: click the Build button to pick one (Shaman: Enhancement / Elemental / Restoration leveling, Rogue: Combat swords). "
        .. "'Save plan as my build' makes your own plan the one the suggestions follow.\n\n"
        .. "The built-in builds are popular leveling paths, not the only right answer - plan your own any time.")
end }

PAGES[#PAGES + 1] = { "Gear", function(p)
    -- notes on the left stop at the stat weights column instead of running under it
    local function NoteL(...) local t = Note(...) t:SetPoint("RIGHT", p, "LEFT", R - 14, 0) return t end
    local class = ns.GEAR_CLASS or select(2, UnitClass("player"))
    local base = "gear.byClass." .. class
    Heading(p, L, -6, "Gear & upgrades")
    NoteL(p, L, -24, "Scores every piece of gear with the stat weights below and compares it to what you wear: "
        .. "green arrow = upgrade, red = downgrade, yellow = upgrade once you're high enough level.")
    Checkbox(p, L, -74, "Gear scoring", "gear.enabled", "Turn the whole thing on or off.")
    Checkbox(p, L, -98, "Arrows on bag items", "gear.arrows", "Green / red / yellow arrow in the corner of gear in your bags.")
    Checkbox(p, L, -122, "Upgrade line in tooltips", "gear.tooltip", "Adds '+12% upgrade for Enhancement' (and the scores) to item tooltips.")
    Checkbox(p, L, -146, "Pick out the best quest reward", "gear.quest",
        "When you turn in a quest with a choice of rewards, marks the biggest upgrade - or the one that sells for most if none are.")
    Stepper(p, L, -176, "Ignore changes under %", "gear.minPct", 1, 0, 20, nil, "Smaller differences than this count as 'about the same'.")
    Choice(p, L, -208, 206, "Spec", base .. ".spec", ns.GEAR_SPECS or { "Default" },
        "Which weights to use. Picking a spec loads its starting weights (your edits below are for the current spec).")
    PushButton(p, L, -290, 206, "Ugly gear sets", function() if ns.OpenGearSets then ns.OpenGearSets() end end,
        "Open", "Opens your character sheet on Ugly gear sets: save outfits (questing, healing...) and swap with one click. "
        .. "|cffffd200/ugear name|r swaps to a set by name.")
    PushButton(p, L, -238, 206, "Reset weights to the preset", function() if ns.GearResetWeights then ns.GearResetWeights() end end,
        "Reset", "Put this spec's weights back to UglyUI's starting values.")
    NoteL(p, L, -270, "Weights are 'how much is one point worth'. Crit and hit are per 1%. Weapon DPS only counts on weapons. "
        .. "Set a stat to 0 to ignore it.")
    local y = -6
    Heading(p, R, y, "Stat weights")
    y = y - 22
    for _, s in ipairs(ns.GEAR_STATS or {}) do
        local maxV = (s[1] == "CRIT" or s[1] == "HIT") and 30 or (s[1] == "DPS" and 20 or 5)
        local step = (s[1] == "CRIT" or s[1] == "HIT" or s[1] == "DPS") and 0.5 or 0.05
        Stepper(p, R, y, s[2], base .. ".w." .. s[1], step, 0, maxV, "%.2f", "Worth of one point of " .. s[2]:lower() .. ".")
        y = y - 26
    end
    Heading(p, L, -326, "Gear check")
    Checkbox(p, L, -348, "GS and UglyScore on players", "gear.scoreTip",
        "Adds a player's GS and UglyScore to their tooltip. Inspects them by itself out of combat.")
    Checkbox(p, L, -372, "Gear check next to the inspect window", "gear.scoreInspect",
        "When you inspect someone: the dungeons and raids around their level, with the GS needed on the left and the UglyScore needed on the right.")
    Checkbox(p, L, -396, "Announce my readiness", "gear.announce",
        "In your own gear check: click a dungeon (or Announce) to post '[UglyUI] The Stockade (22-30): lvl 21 (1 under), "
        .. "GS 214/180 ready, UglyScore 145 - READY' in party, raid, guild or say. Ready / almost / not ready goes by your level and GS.")
    Checkbox(p, L, -420, "Add my spec to it", "gear.announceSpec", "Puts the spec you're geared for at the end, e.g. (Enhancement).")
    Checkbox(p, L, -444, "Ding! on level up", "gear.ding",
        "When you level up: '[UglyUI] Ding! Level 22! GS 214, UglyScore 145. Ready for: Stockade, Shadowfang Keep; almost: Blackfathom Deeps'.")
    Choice(p, L, -476, 206, "Ding! goes to", "gear.dingTo", { "guild", "party", "both" },
        "Guild chat, your group (party / raid / instance), or both. If you're in neither it just shows in your own chat.")
    Checkbox(p, L, -504, "Ding! lists dungeons I'm ready for", "gear.dingReady",
        "Adds the dungeons around your new level you're geared for (and the ones you're close on). /ucheck ding shows a preview.")
    NoteL(p, L, -536, "UglyScore is UglyUI's own: it works out the player's spec and scores how well their gear suits it. "
        .. "/ucheck shows the gear check for your target, or yourself. |cffffd200/ucheck party stockade|r (or guild / say / raid) "
        .. "announces straight away.")
end }

PAGES[#PAGES + 1] = { "Crafting", function(p)
    Heading(p, L, -6, "Ugly crafting")
    Note(p, L, -24, "Open any profession (Cooking and First Aid too) and a helper pops up next to it: it plans the cheapest "
        .. "way to level from what's in your bags, using the real skill-up odds, and gives you a Craft button. "
        .. "'Cost' is what you use up, minus what the result sells back for, per skill point.")
    Checkbox(p, L, -76, "Crafting helper", "craft.enabled", "Turn the whole helper on or off.")
    Checkbox(p, L, -100, "Side panel: auto-open", "craft.autoShow",
        "Only when it shows as a side panel (below). As a tab, use 'Open on the Ugly crafting tab' instead.")
    Checkbox(p, L, -124, "Only orange and yellow", "craft.skipGreen", "Never suggest green recipes (they only sometimes give a point).")
    Checkbox(p, L, -148, "Count what crafts sell for", "craft.countSell",
        "Take off what the thing you make sells to a vendor for. Turn off if you keep what you make instead of vendoring it.")
    Checkbox(p, L, -172, "Vendor shopping tips", "craft.buyHelp",
        "Say when buying cheap vendor reagents (thread, salt, spices...) would let you level cheaper, and buy them with one click at a vendor that sells them.")
    Checkbox(p, L, -196, "Count my bank too", "craft.includeBank",
        "Also count what's in your bank when working out what you can make. You still need it in your bags to craft.")
    Checkbox(p, L, -220, "Leftovers panel at vendors", "craft.leftovers",
        "Next to the vendor window: a button that puts your armor kits on unenchanted gear (one per click), and one "
        .. "that sells the gear and kits you crafted for skill points. Never sells materials, food, bandages, potions, "
        .. "possible upgrades, or anything you /ucraft keep.")
    Stepper(p, L, -250, "Most per 'Craft all'", "craft.maxBatch", 5, 5, 100, nil,
        "The most 'Craft all' makes in one go. It also stops early when another recipe becomes the better choice.")
    Stepper(p, L, -276, "Options listed", "craft.listSize", 1, 2, 12, nil, "How many other options the helper lists.")
    Stepper(p, L, -302, "Scale", "craft.scale", 0.05, 0.6, 1.6, "%.2f", "Size of the helper window.")
    Heading(p, L, -338, "Profession window")
    Choice(p, L, -358, 206, "Helper shows as", "craft.dock", { "tab", "side" },
        "Tab = an 'Ugly crafting' tab on the profession window, above its profession tabs. Side = a separate panel beside the window.")
    Checkbox(p, L, -386, "Open on the Ugly crafting tab", "craft.openTab", "Profession windows open straight to the helper (click the recipes tab for Blizzard's list).")
    Checkbox(p, L, -410, "Theme the profession window", "craft.skin",
        "Dark backdrop and borders in your color on the profession window. Turning it off fully needs a /reload.")
    Checkbox(p, L, -434, "Cost to craft in tooltips", "craft.tooltip",
        "Items you can make show what the materials cost (auction and vendor prices), and what you'd make or lose auctioning it. Works on all "
        .. "your characters. Open each profession once to save its recipes, and use 'Craft mats' on the Treasurer tab to update prices.")
    PushButton(p, R, -76, 206, "Open the helper", function() if ns.ShowCraftHelper then ns.ShowCraftHelper(true) end end,
        "Open", "Shows the helper. Open a profession first so it has something to look at.")
    Note(p, R, -108, "Ways to open it:\n- the UglyUI crest next to each profession in your professions book\n"
        .. "- the 'Ugly crafting' tab on the right of the profession window\n- |cffffd200/ucraft|r or |cffffd200/ugly craft|r\n\n"
        .. "Click any recipe in its list to craft that one instead.\n\n"
        .. "Odds marked 'estimate' are for recipes it doesn't know the skill numbers of yet - it learns them as you level. "
        .. "Vendor prices are learned whenever you open a vendor.")
end }

-- Helpers: a General tab plus one tab per spec of your class. The Helpers module says what goes on each
-- tab (ns.HelperPage); this lays it out in two columns.
local function HelperItems(p, items)
    local y = { L = -6, R = -6 }
    local function Small(x, yy, text)
        local t = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        t:SetPoint("TOPLEFT", x, yy)
        t:SetWidth(236)
        t:SetJustifyH("LEFT")
        t:SetText(text or "")
        return t
    end
    for _, it in ipairs(items) do
        local col = it.col == "R" and "R" or "L"
        local x = col == "R" and R or L
        local k = it[1]
        if k == "head" then
            if y[col] ~= -6 then y[col] = y[col] - 10 end
            Heading(p, x, y[col], it[2])
            y[col] = y[col] - 22
        elseif k == "check" then
            Checkbox(p, x, y[col], it[2], it[3], it[4])
            y[col] = y[col] - 24
        elseif k == "step" then
            Stepper(p, x, y[col], it[2], it[3], it[4], it[5], it[6], it[7], it[8])
            y[col] = y[col] - 28
        elseif k == "choice" then
            Choice(p, x, y[col], 206, it[2], it[3], it[4], it[5])
            y[col] = y[col] - 28
        elseif k == "text" then
            Small(x, y[col] - 2, it[2])
            TextBox(p, x, y[col] - 16, 236, it[3], it[2], it[4])
            y[col] = y[col] - 46
        elseif k == "note" then
            Small(x, y[col] - 2, it[2])
            y[col] = y[col] - (it[3] or 28)
        elseif k == "dyn" then
            Dynamic(Small(x, y[col] - 2), it[2])
            y[col] = y[col] - 20
        end
    end
end

PAGES[#PAGES + 1] = { "Helpers", function(p)
    if not (ns.HelperTabs and ns.HelperPage) then
        Heading(p, L, -6, "Helpers")
        Note(p, L, -26, "Switch the Helpers module on (Modules tab) to set up its timers, trackers and reminders.")
        return
    end
    local names, frames, btns = ns.HelperTabs(), {}, {}
    local function Select(i)
        for j, f in ipairs(frames) do f:SetShown(j == i) end
        for j, b in ipairs(btns) do
            b.bar:SetShown(j == i)
            local on = j == i
            b:GetFontString():SetTextColor(on and 1 or 0.7, on and 1 or 0.7, on and 1 or 0.75)
        end
    end
    local w = math.min(120, math.floor((500 - (#names - 1) * 4) / #names))
    for i, name in ipairs(names) do
        local b = PushButton(p, L + (i - 1) * (w + 4), -2, w, name, function() Select(i) end,
            name, i == 1 and "Helpers every character gets, and which spec's helpers run." or ("Helpers for " .. name .. "."))
        b.bar = Paint(b:CreateTexture(nil, "OVERLAY"), "edge")
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 1, 1)
        b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        btns[i] = b
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("TOPLEFT", 0, -34)
        f:SetPoint("BOTTOMRIGHT")
        frames[i] = f
        local ok, items = pcall(ns.HelperPage, name)
        if ok and type(items) == "table" then HelperItems(f, items) end
    end
    local cur = ns.HelperActiveSpec and ns.HelperActiveSpec()
    local pick = 1
    for i, n in ipairs(names) do if n == cur then pick = i end end
    Select(pick)
end }


PAGES[#PAGES + 1] = { "Damage Meter", function(p)
    Heading(p, L, -6, "Damage meter")
    Note(p, L, -24, "Damage, healing and more for you and your group, from the game's own fight totals. "
        .. "Drag its header to move it. /umeter shows or hides it, /umeter reset clears it.")
    Checkbox(p, L, -62, "Meter window", "meter.shown", "Show or hide the meter window (same as /umeter).")
    Checkbox(p, L, -86, "Mini meters under unit frames", "meter.mini",
        "A small bar under your frame and each party frame with just that person's number (what the meter is showing). "
        .. "Needs UglyUI's unit frames. Party frames get spaced out to fit.")
    Checkbox(p, L, -110, "Only show in fights / groups", "meter.hideOOC", "Hide the window while you're solo and out of combat.")
    Checkbox(p, L, -134, "Per second next to totals", "meter.perSecond", "DPS / HPS next to the damage and healing totals.")
    Choice(p, L, -164, 206, "Showing", "meter.mode", ns.METER_MODES or { "damage" }, "What the meter (and the mini meters) show. Also: click the left button on the meter.")
    Choice(p, L, -192, 206, "Fight", "meter.session", ns.METER_SESSIONS or { "current", "overall" },
        "Current fight or everything since the last reset. Earlier fights: click the fight button on the meter.")
    Heading(p, R, -6, "Size")
    Stepper(p, R, -24, "Rows", "meter.rows", 1, 3, 25, nil, "How many people it lists.")
    Stepper(p, R, -50, "Width", "meter.width", 10, 160, 500, nil, "Width of the meter.")
    Stepper(p, R, -76, "Row height", "meter.rowHeight", 1, 12, 32, nil, "Height of each bar.")
    Stepper(p, R, -102, "Scale", "meter.scale", 0.05, 0.5, 2, "%.2f", "Size of the whole meter.")
    Stepper(p, R, -128, "Background", "meter.alpha", 0.05, 0, 1, "%.2f", "How solid the background is.")
    Note(p, R, -162, "In dungeons the game sometimes hands over numbers as 'secret' values: they still show, "
        .. "but can't be shortened (so you may see full numbers there).")
end }


PAGES[#PAGES + 1] = { "Fanfare", function(p)
    Heading(p, L, -6, "Victory & level-up")
    Checkbox(p, L, -24, "Battle summary", "fun.summary.enabled",
        "A JRPG-style victory window at the side of the screen after each fight: time, damage, kills, EXP, gold, loot, best combo, score and rank. Fades on its own.")
    Choice(p, L, -50, 206, "Summary side", "fun.summary.side", ns.SUMMARY_SIDES, "Which side of the screen the summary slides in on.")
    Stepper(p, L, -78, "Show for (sec)", "fun.summary.secs", 1, 3, 60, nil, "How long before it fades (mouse over it to keep it).")
    Stepper(p, L, -104, "Min fight (sec)", "fun.summary.minFight", 1, 0, 60, nil, "Skip the summary for fights shorter than this (unless you killed something).")
    -- only does something with the battle summary on and the Game Over screen off: dimmed otherwise
    local defeat = Checkbox(p, L, -130, "Show defeat screens", "fun.summary.showDefeat",
        "Also show a battle summary when you die. Only used when Battle summary is on and the Game Over screen "
        .. "(right) is off - Game Over replaces it and shows that fight on its own card.")
    local defeatRefresh = defeat.Refresh
    defeat.Refresh = function(self)
        defeatRefresh(self)
        local used = Get("fun.summary.enabled") and not Get("fun.gameover.enabled")
        self:SetAlpha(used and 1 or 0.4)
    end
    Checkbox(p, L, -154, "Level-up toast", "fun.levelup.enabled", "A JRPG-style window with your new level and stat gains.")
    Choice(p, L, -182, 206, "Window style", "fun.windowStyle", ns.WINDOW_STYLES, "Ugly = stage-clear card with your theme's edge art, rank badge and counting stat tiles.  Theme = plain window in your colors.  JRPG = classic blue RPG window.")

    Heading(p, L, -218, "Score & combos")
    Checkbox(p, L, -236, "Score & combos", "fun.score.enabled",
        "Just for fun: every cast, hit, crit and kill scores points, chained actions build a combo multiplier, and your best session score is saved per character.")
    Checkbox(p, L, -260, "Arcade score display", "fun.score.hud", "SCORE / COMBO / HI-SCORE readout at the top of the screen (unlock to move it).")
    Stepper(p, L, -288, "Combo window (sec)", "fun.score.comboWindow", 0.5, 1, 10, "%.1f", "How long you can pause between actions before the combo drops.")
    PushButton(p, L, -316, 206, "Reset session score", function() ns.ResetSessionScore() end,
        "Reset", "Start this session's score over (your saved high score stays).")

    Heading(p, R, -6, "Crits")
    Checkbox(p, R, -24, "Crit banner", "fun.crit.banner", "Big 'SHOCKING!' / 'WALLOP!' style text when you land a critical hit.")
    Checkbox(p, R, -48, "Crit sound", "fun.crit.sound", "Chiptune stinger on crits.")
    Note(p, R, -84, "Sounds and the announcer voice are on the Sound & Voice tab.")

    Heading(p, R, -120, "Game over")
    Checkbox(p, R, -138, "Game Over screen", "fun.gameover.enabled",
        "When you die: an arcade GAME OVER screen with your score, then CONTINUE (take a rez, use Reincarnation / soulstone, or release) or QUIT (exit the game). Also shows CONTINUE? when you reach your body as a ghost. Replaces the defeat summary.")
    Heading(p, R, -200, "Level-up window")
    PushButton(p, R, -276, 206, "Last level-up", function() if ns.ShowLastLevelUp then ns.ShowLastLevelUp() end end,
        "Replay", "Show your last level-up window again (new spells, talents and stats). Also |cffffd200/ugly levelup|r.")
    Checkbox(p, R, -304, "Hide the game's level-up message", "fun.levelup.hideGame", "The game's own 'You've reached level...' message lands on top of this window. It stays hidden while the level-up toast is on.")
    Stepper(p, R, -218, "Stays for (sec)", "fun.levelup.secs", 5, 5, 120, nil,
        "How long the level-up window stays. It waits while you're in a fight, and hovering it keeps it up. /ugly levelup brings the last one back.")
    PushButton(p, R, -164, 206, "Preview game over", function() ns.GameOverTest() end, "Preview", "Show the Game Over screen now (buttons just close it).")
    Note(p, L, -390, "/ugly fanfare shows a sample crit and victory screen.")
end }

PAGES[#PAGES + 1] = { "Sound & Voice", function(p)
    Heading(p, L, -6, "Sounds")
    Checkbox(p, L, -24, "Sound pack", "fun.sounds.enabled", "UglyUI's own retro sounds. Pick which events below.")
    Checkbox(p, L, -48, "Procs", "fun.sounds.procs", "When a tracked proc lights up.")
    Checkbox(p, L + 110, -48, "Warnings", "fun.sounds.warnings", "The ping when your imbue / poison is missing or running low. Off by default.")
    Checkbox(p, L, -72, "Combos", "fun.sounds.combos", "Combo milestones and new high score.")
    Checkbox(p, L + 110, -72, "Victory", "fun.sounds.victory", "End-of-fight jingle.")
    Checkbox(p, L, -96, "Level up", "fun.sounds.levelup", "Level-up fanfare.")
    Checkbox(p, L + 110, -96, "Clicks", "fun.sounds.clicks", "A tiny blip on every UglyUI button press (busy!).")

    Heading(p, L, -132, "Announcer voice")
    Checkbox(p, L, -150, "Announcer", "fun.voice.enabled",
        "Arcade announcer lines: CRITICAL!, SUPER COMBO!, VICTORY!, LEVEL UP!")
    Checkbox(p, L, -174, "Crits", "fun.voice.crits", "Call out crits.")
    Checkbox(p, L + 110, -174, "Combos", "fun.voice.combos", "Call out combo milestones.")
    Checkbox(p, L, -198, "Victory", "fun.voice.victory", "Victory! / Perfect! / Game over")
    Checkbox(p, R, -198, "Finishers", "fun.voice.finish", "KO!, FINISHED!, OVERKILL! or OBLITERATED! when you kill something at the end of a combo of 6, 10, 15 or 25.")
    Checkbox(p, L + 110, -198, "Level up", "fun.voice.levelup", "Level up!")
    Stepper(p, L, -226, "Robot volume", "fun.voice.volume", 10, 0, 100, nil, "How loud the robot voice is. Recorded lines follow the game's master volume.")
    Stepper(p, L, -252, "Robot speed", "fun.voice.rate", 1, -10, 10, nil, "How fast the robot talks (0 = normal, higher = faster).")
    Stepper(p, L, -278, "Robot voice", "fun.voice.voice", 1, 1, 10, nil, "Which of your system's text-to-speech voices to use.")
    Heading(p, R, -222, ns.announcerFile and "Who's talking" or "Who's talking (needs Ugly Announcer Pack)")
    local who = " Arena: stadium announcer. Monster: deep and gravelly. Demon: deeper and slower. Robot: your computer's text-to-speech voice."
    Choice(p, R, -242, 206, "Outdoors", "fun.voice.outdoors", ns.ANNOUNCERS, "Everywhere that isn't a dungeon or raid, battlegrounds too." .. who)
    Choice(p, R, -268, 206, "Dungeons", "fun.voice.dungeons", ns.ANNOUNCERS, "In dungeons." .. who)
    Choice(p, R, -294, 206, "Raids", "fun.voice.raids", ns.ANNOUNCERS, "In raids." .. who)
    Checkbox(p, R, -324, "Gets wilder as you play", "fun.voice.hype", "More stutter, echo and bass the longer your session goes and the more you kill. Dungeons and raids start a step up. Starts over when you log in.")
    Heading(p, L, -344, "Comic book bubbles")
    Checkbox(p, L, -362, "Action bubbles", "fun.voice.comic", "Whatever the announcer calls out also pops up in a comic book bubble, left or right of you. Bigger and shakier as he gets wilder. Needs the announcer on. Leveling up only gets one when the level-up toast is off.")
    Stepper(p, L, -390, "Bubble size", "fun.voice.comicSize", 0.1, 0.5, 2, "%.1f", "How big the bubbles are.")
    PushButton(p, L, -418, 206, "Test a bubble", function()
        if ns.GetDB().fun.voice.comic == false then ns.P("tick Action bubbles first.") return end
        local t = { { "Critical!", "crits" }, { "KO!", "finish" }, { "Super combo!", "combos" }, { "Victory!", "victory" }, { "Obliterated!", "finish" }, { "Level up!", "levelup" } }
        ns.bubbleTest = (ns.bubbleTest or 0) % #t + 1
        ns.Comic(t[ns.bubbleTest][1], t[ns.bubbleTest][2], ns.bubbleTest % 3 + 1)
    end, "Test", "Pops one up without the voice. Click again for the next one.")
    local says, at = { "Ugly combo!", "Obliterated!", "Legendary!", "Game over" }, 0
    PushButton(p, L, -308, 206, "Test announcer", function()
        at = at + 1
        local i = math.floor((at - 1) / 3) % #says + 1
        local r = ns.Say(says[i], nil, (at - 1) % 3 + 1)
        if r == "robot" and not ns.announcerFile then ns.P("that's the robot. For the real announcers, install |cffffd200Ugly Announcer Pack|r.") end
        if r == "novoice" then ns.P("no text-to-speech voices found on this computer. Windows: Settings > Time & language > Speech.")
        elseif r == "none" then ns.P("the game won't play text-to-speech right now.")
        elseif not ns.GetDB().fun.voice.enabled then ns.P("that's how it sounds. Tick Announcer to hear it while you play.") end
    end, "Test", "Click again and again: each line at all three levels, calm to wild, in the voice for where you are.")
    Note(p, R, -24, "Sounds play for UglyUI events only: procs and imbue warnings from the class helpers, combos, victories "
        .. "and level-ups from the Fanfare module, and button clicks. Hazard alarms and whispers have their own sound switches "
        .. "on their tabs.\n\nThe announcer voices come with Ugly Announcer Pack, an addon of its own, and play at the game's master volume. Without it, your computer's text-to-speech does the talking.")
end }



PAGES[#PAGES + 1] = { "Modules", function(p)
    Heading(p, L, -6, "Optional modules")
    Note(p, L, -24, "UglyUI is a light core (bars, themes, profiles, settings) plus these optional modules. A module that's off "
        .. "doesn't load at all - no code, no frames, no events. Turning one on loads it right away; turning one off finishes "
        .. "after a /reload. Hover a module for what it does.")
    local cols = { L, R }
    local y = { -66, -66 }
    local byCat = {}
    for _, m in ipairs(ns.MODULE_LIST) do
        local c = m.cat or "look"
        byCat[c] = byCat[c] or {}
        if not m.under then
            table.insert(byCat[c], m)
            for _, k in ipairs(ns.MODULE_LIST) do if k.under == m.key then table.insert(byCat[c], k) end end
        end
    end
    -- fill the shorter column with each category
    for _, cat in ipairs(ns.MODULE_CATS or {}) do
        local list = byCat[cat.key]
        if list then
            local ci = (y[1] >= y[2]) and 1 or 2
            local x = cols[ci]
            Heading(p, x, y[ci], cat.name)
            y[ci] = y[ci] - 20
            for _, m in ipairs(list) do
                local yy = y[ci]
                local ix = m.under and x + 14 or x   -- a sub module: tucked in under its parent
                local ic = p:CreateTexture(nil, "ARTWORK")
                ic:SetTexture(m.icon)
                ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                ic:SetSize(18, 18)
                ic:SetPoint("TOPLEFT", ix, yy - 2)
                local cb = Checkbox(p, ix + 22, yy, m.name, "modules." .. m.key,
                    m.desc .. "\n\nLoads the " .. m.addon .. " folder. Off = not loaded at all.")
                cb:SetScript("OnClick", function(self)
                    ns.SetModule(m.key, self:GetChecked() and true or false)
                    ns.RefreshConfig()
                end)
                local st = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                st:SetPoint("TOPLEFT", x + 182, yy - 5)
                st:SetJustifyH("LEFT")
                Dynamic(st, function()
                    local on, loaded = ns.ModuleOn(m.key), ns.ModuleLoaded(m.key)
                    if on and loaded then return "|cff55ff55on|r"
                    elseif on then return "|cffff5555failed|r"
                    elseif loaded then return "|cffffcc00reload|r" end
                    return "|cff777777off|r"
                end)
                y[ci] = y[ci] - 20
            end
            y[ci] = y[ci] - 10
        end
    end
    local by = math.min(y[1], y[2]) - 4
    PushButton(p, L, by, 150, "Everything on", function()
        for _, m in ipairs(ns.MODULE_LIST) do if not ns.ModuleOn(m.key) then ns.SetModule(m.key, true) end end
        ns.RefreshConfig()
    end, "Everything on", "Load every module.")
    PushButton(p, L + 160, by, 150, "Lightweight", function()
        local keep = { drawer = true, hazards = true, arrow = true, chat = true, panic = true }
        for _, m in ipairs(ns.MODULE_LIST) do
            if ns.ModuleOn(m.key) ~= (keep[m.key] or false) then ns.SetModule(m.key, keep[m.key] or false) end
        end
        ns.RefreshConfig()
    end, "Lightweight", "Just the core plus the handy everyday modules: PANIC bar, minimap drawer, hazard alarms, waypoint arrow and whisper windows.")
    local rl = PushButton(p, L + 320, by, 170, "Reload UI", function() ReloadUI() end, "Reload UI",
        "Reloads the interface so modules you turned off are fully unloaded.")
    rl.Refresh = function(self) self:SetText(ns.needReload and "|cffffcc00Reload to finish|r" or "Reload UI") end
    widgets[#widgets + 1] = rl
end }

PAGES[#PAGES + 1] = { "PANIC Bar", function(p)
    Heading(p, L, -6, "PANIC bar")
    Checkbox(p, L, -24, "PANIC button", "panic.enabled",
        "The PANIC button in the corner. Click it (works in combat) to open or close your emergency bar.")
    Stepper(p, L, -54, "Buttons", "panic.count", 1, 1, 12, nil, "How many buttons the bar has.")
    Stepper(p, L, -80, "Button size", "panic.size", 2, 24, 64, nil, "Size of the bar's buttons.")
    Stepper(p, L, -106, "Scale", "panic.scale", 0.05, 0.5, 2.5, "%.2f", "Size of the PANIC button and bar.")
    Choice(p, L, -134, 206, "Opens to the", "panic.direction", ns.PANIC_DIRECTIONS or { "right", "up", "left" },
        "Which way the bar slides out from the PANIC button.")
    Checkbox(p, L, -162, "Open on mouse-over", "panic.hoverOpen", "Also open the bar when your mouse touches the PANIC button (it closes when you move away). "
        .. "Click the button to keep it open; click again to close it.")
    Action(p, L, -190, 206, function()
        local k = Get("panic.key")
        return "Keybind: " .. ((k and k ~= "") and k or "none")
    end, function()
        if ns.EnterBindMode then ns.EnterBindMode({ kind = "panic" }) end
    end, "PANIC keybind", "Click, then press a key to open/close the PANIC bar with it.")
    PushButton(p, L + 212, -190, 40, "Clear", function() ns.Sub("panic").key = "" ns.SafeApply() end,
        "Clear keybind", "Removes the PANIC keybind.")

    Heading(p, L, -226, "Low health")
    Stepper(p, L, -244, "Low health at %", "panic.lowHP", 5, 5, 60, nil, "What counts as 'panic time'.")
    Checkbox(p, L, -270, "Pulse the button", "panic.glow", "The PANIC button glows and pulses red while you're under that health.")
    Checkbox(p, L, -294, "Open by itself (out of combat)", "panic.autoOpen",
        "Opens the bar when you're low out of combat, or the moment a fight ends while you're low. "
        .. "WoW doesn't let addons open bars by themselves during combat - that's what the pulse is for.")
    Checkbox(p, L, -318, "Alarm sound", "panic.alertSound", "A short alarm when you drop under the low health line.")
    Checkbox(p, L, -342, "Big PANIC! banner", "panic.banner", "Flashes PANIC! in the middle of the screen when you drop low.")

    Heading(p, L, -378, "Call it out")
    Checkbox(p, L, -396, "Shout fear, sleep, banish, silence in party", "panic.ccShout", "When you get feared, put to sleep, banished or silenced, UglyUI says so in party chat, like \"Feared! (Psychic Scream, 8 sec)\", so your group knows. Party chat even in a raid, so only your own raid group sees it. Only while you're in a group.")
    Checkbox(p, L, -420, "Stuns, charms and polymorphs too", "panic.ccStun", "Also call out stuns, charms, mind control, polymorph and other disorients.")

    Heading(p, R, -6, "Filling it")
    PushButton(p, R, -24, 206, "Fill empty slots for me", function() if ns.PanicFill then ns.PanicFill() end end,
        "Fill for me", "Puts your hearthstone, best healthstone, potions and bandages from your bags, plus class escapes "
        .. "(Vanish, Evasion, Sprint / Astral Recall, Healing Wave...) into the empty slots. Never replaces anything.")
    Checkbox(p, R, -52, "Top it up by itself", "panic.autoFill",
        "When you get something new and useful (a better potion, bandages, an escape spell you just learned), it goes into "
        .. "a free slot on its own, out of combat. Anything you take off stays off. Right-click the PANIC button to fill it any time.")
    Note(p, R, -80, "Or drag anything onto the buttons - spells, items, macros, mage food and water, mounts. "
        .. "While the bars are locked, hold Alt to drag something off. Right-click the PANIC button to fill empty slots.")
    local slots = Note(p, R, -138, "")
    Dynamic(slots, function()
        local range, from = "?", nil
        if ns.PanicSlots then range, from = ns.PanicSlots() end
        return ("Uses action slots |cffffd200%s|r%s."):format(range,
            (from and from ~= "custom") and " (Blizzard's extra bar slots, which nothing else in UglyUI uses)" or "")
    end)
    Choice(p, R, -176, 206, "First slot", "panic.start", { 0, 169, 157, 145, 37, 49, 61, 25, 13 },
        "0 = automatic (recommended). Only change this if the PANIC bar shares slots with something you use. "
        .. "Each choice is the first of 12 slots in a row.")
end }

PAGES[#PAGES + 1] = { "Debug", function(p)
    Heading(p, L, -6, "Debug log")
    local cb = Checkbox(p, L, -24, "Debug mode", "debugDummy",
        "While on: Lua errors are logged quietly instead of popping up, the 'interface is experiencing a lot of errors' nag "
        .. "and the 'blocked from an action only available to the Blizzard UI' popup are held back, and every problem is "
        .. "written to the log with where you were. Turn it on before a dungeon run.")
    cb:SetScript("OnClick", function(self) ns.SetDebug(self:GetChecked() and true or false) end)
    cb.Refresh = function(self) self:SetChecked(ns.DebugEnabled and ns.DebugEnabled() or false) end
    local count = Note(p, L, -52, "")
    Dynamic(count, function()
        local errs, ours = 0, 0
        if ns.DebugCount then errs, ours = ns.DebugCount() end
        return ("Logged: |cffffd200%d|r problem%s, |cffffd200%d|r mention UglyUI."):format(errs, errs == 1 and "" or "s", ours)
    end)
    PushButton(p, L, -76, 206, "Show the log", function() if ns.ShowDebugLog then ns.ShowDebugLog() end end,
        "Show the log", "Opens the log in a box. Ctrl+A then Ctrl+C copies it.")
    PushButton(p, L, -104, 206, "Save the log to disk", function() if ns.SaveDebugLog then ns.SaveDebugLog() end end,
        "Save to disk", "Reloads your UI, which makes WoW write the log into your SavedVariables file right away "
        .. "(otherwise that only happens when you log out).")
    PushButton(p, L, -132, 206, "Clear the log", function() if ns.ClearDebugLog then ns.ClearDebugLog() end end,
        "Clear", "Empties the log. Do this before a new test run.")
    Note(p, R, -24, "How to report a bug:\n\n1. Type |cffffd200/ugly log|r (or Show the log) and press Ctrl+C.\n"
        .. "2. Type |cffffd200/ugly discord|r for the link to our Discord.\n"
        .. "3. Start a post in |cffffd200bug-reports|r, paste the log with Ctrl+V and say what you were doing.\n\n"
        .. "UglyUI's own errors are always logged, you don't need Debug mode for that.\n\n"
        .. "The log is also saved to your SavedVariables file when you log out or /reload:\n"
        .. "|cffaaaaaaWorld of Warcraft\\_forever_\\WTF\\Account\\<account>\\SavedVariables\\UglyUI.lua|r\n\n"
        .. "Repeated errors are counted instead of listed over and over. Debug mode stays on until you turn it off.")
end }

PAGES[#PAGES + 1] = { "Button Drawer", function(p)
    Heading(p, L, -6, "Minimap button drawer")
    Checkbox(p, L, -24, "Collect minimap buttons", "drawer.enabled",
        "Gathers the other minimap buttons into one drawer. Hover the UglyUI minimap button to open it.")
    Choice(p, L, -54, 206, "Opens to the", "drawer.side", ns.DRAWER_SIDES or { "left", "right", "below" },
        "Which side of the UglyUI button the drawer pops out on.")
    Stepper(p, L, -82, "Buttons per row", "drawer.perRow", 1, 2, 10, nil, "How many buttons sit in each row of the drawer.")
    local cnt = Note(p, L, -116, "")
    Dynamic(cnt, function() return ("Buttons in the drawer right now: |cffffd200%d|r"):format(ns.DrawerCount and ns.DrawerCount() or 0) end)
    PushButton(p, L, -140, 206, "Open the drawer", function()
        if ns.OpenDrawer and ns.minimapButton then ns.OpenDrawer(ns.minimapButton) end
    end, "Open", "Pops the drawer open next to the UglyUI minimap button.")
    Note(p, R, -24, "Buttons are picked up a few seconds after you log in, so slow-loading ones are caught too. "
        .. "Blizzard's own minimap buttons (tracking, calendar, clock, queue) are left where they are.\n\n"
        .. "Turned the drawer off and a button didn't come back? Type /reload.")
end }

PAGES[#PAGES + 1] = { "Chat", function(p)
    Heading(p, L, -6, "Whisper windows")
    Checkbox(p, L, -24, "Whisper windows", "chat.enabled",
        "Every whisper conversation (including Battle.net friends) gets its own small chat window you can move, resize and minimize.")
    Checkbox(p, L, -48, "Hide whispers from main chat", "chat.hideFromChat", "Whispers only show in their window, keeping your main chat clean.")
    Checkbox(p, L, -72, "Sound on new whisper", "chat.sound", "A soft chime when a new whisper arrives.")
    Checkbox(p, L, -96, "Timestamps", "chat.showTime", "Clock time on each line.")
    Checkbox(p, L, -120, "Keep history", "chat.history", "Remember recent messages per person between sessions (saved for this character).")
    Stepper(p, L, -150, "History lines", "chat.maxHistory", 10, 20, 300, nil, "How many lines to keep per conversation.")
    Stepper(p, L, -176, "Font size", "chat.fontSize", 1, 9, 20, nil, "Text size in the windows.")
    Stepper(p, L, -202, "Width", "chat.width", 10, 240, 700, nil, "Default width for new windows.")
    Stepper(p, L, -228, "Height", "chat.height", 10, 160, 600, nil, "Default height for new windows.")
    PushButton(p, R, -24, 206, "Open a test window", function()
        if ns.OpenWhisper then ns.OpenWhisper(UnitName("player")) end
    end, "Test", "Opens a window for yourself so you can see the style.")
    PushButton(p, L, -262, 206, "Recent whispers", function() if ns.ShowRecentWhispers then ns.ShowRecentWhispers() end end,
        "Show", "Everyone who whispered you lately - click one to open the conversation.")
    Note(p, R, -56, "Window buttons: invite to group, add friend, who, ignore, clear, minimize and close. Minimized "
        .. "conversations sit in the dock and light up when someone writes.\n\nType |cffffd200/uw name|r to start a conversation.")

    -- 1337 text (Leet.lua, part of the whisper windows module)
    local d = ns.GetDB()
    if type(d.leet) ~= "table" then d.leet = { style = "fancy", auto = false } end
    Heading(p, R, -170, "1337 text")
    Checkbox(p, R, -188, "Auto-translate what I send", "leet.auto",
        "Everything you send in chat and whisper windows is turned into 1337 text as you press Enter. Slash commands, "
        .. "links, raid marks and smileys are left alone. Same as |cffffd200/leet auto|r.")
    Choice(p, R, -214, 206, "Style", "leet.style", { "fancy", "1337", "mixed" },
        "Fancy: Hëllø (lookalike letters)\n1337: h3ll0 (numbers)\nMixed: H3llø (both)\n\nOnly uses letters WoW's chat font can show, so nobody sees boxes.")
    PushButton(p, R, -242, 206, "Open the 1337 text tool", function()
        if ns.ShowLeet then ns.ShowLeet()
        else ns.P("the 1337 tool comes with the Whisper windows module - turn it on in Modules, then restart WoW.") end
    end, "1337 text", "Type something, see it in the cool style, then copy it or put it in chat. Also |cffffd200/leet|r or |cffffd200/1337|r.")
    PushButton(p, R, -268, 206, "Copy my last message", function()
        if ns.ShowLeetCopy then ns.ShowLeetCopy()
        else ns.P("the 1337 tool comes with the Whisper windows module - turn it on in Modules, then restart WoW.") end
    end, "Copy my last message", "Puts the last message you sent (as it went out) in the 1337 box, selected - press Ctrl+C to copy it. "
        .. "WoW doesn't let addons copy for you. Also |cffffd200/leet copy|r.")

    -- translate right here: type on top, the cool version shows underneath (Ctrl+A, Ctrl+C to copy)
    local lbl = Paint(p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), "text")
    lbl:SetPoint("TOPLEFT", R, -298)
    lbl:SetText("Type here:")
    local leetIn = CreateFrame("EditBox", nil, p)
    leetIn:SetSize(206, 22)
    leetIn:SetPoint("TOPLEFT", R, -312)
    leetIn:SetAutoFocus(false)
    leetIn:SetMaxBytes(256)
    leetIn:SetFontObject("ChatFontNormal")
    leetIn:SetTextInsets(6, 6, 0, 0)
    Frame1px(leetIn)
    local leetOut = CreateFrame("EditBox", nil, p)
    leetOut:SetSize(206, 22)
    leetOut:SetPoint("TOPLEFT", R, -340)
    leetOut:SetAutoFocus(false)
    leetOut:SetFontObject("ChatFontNormal")
    leetOut:SetTextInsets(6, 6, 0, 0)
    Frame1px(leetOut)
    local function Translate()
        local txt = leetIn:GetText() or ""
        leetOut.value = (ns.Leetify and txt ~= "") and ns.Leetify(txt) or txt
        leetOut:SetText(leetOut.value)
    end
    leetIn:SetScript("OnTextChanged", Translate)
    leetIn:SetScript("OnEnterPressed", function() leetOut:SetFocus() leetOut:HighlightText() end)
    leetIn:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- the result is for copying: edits snap back to the translation
    leetOut:SetScript("OnTextChanged", function(self, user)
        if user and self.value and self:GetText() ~= self.value then self:SetText(self.value) self:HighlightText() end
    end)
    leetOut:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    leetOut:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    Tip(leetIn, "Type here", "Whatever you type shows up underneath in your 1337 style. Press Enter to select it.")
    Tip(leetOut, "Cool version", "Click it (or press Enter above) to select it, then Ctrl+C to copy and Ctrl+V to paste in chat.")
    widgets[#widgets + 1] = { Refresh = Translate }   -- picks up a new Style straight away
end }

PAGES[#PAGES + 1] = { "Hazards", function(p)
    Heading(p, L, -6, "Hazard alarms")
    Checkbox(p, L, -24, "Hazard alarms", "hazard.enabled",
        "Warns you when you're standing in something bad or taking a dangerous burst of damage.")
    Checkbox(p, L, -48, "Alarm sounds", "hazard.sound", "A loud alarm for 'GET OUT!' and a lower one for heavy damage.")
    Checkbox(p, L, -72, "Screen flash", "hazard.flash", "Red flash around the screen edges with the warning text.")
    Checkbox(p, L, -96, "Breath & fatigue", "hazard.breath", "Warns when you're running out of air or swimming into fatigue.")
    Stepper(p, L, -126, "Ticks to alarm", "hazard.ticks", 1, 2, 6, nil,
        "How many magic/elemental damage ticks within 3 seconds count as 'standing in something'.")
    Stepper(p, L, -152, "Heavy hit %", "hazard.spikePct", 5, 10, 60, nil,
        "Percent of your health lost within 1.5 seconds that sets off the heavy damage alarm.")
    Note(p, L, -186, "Extra debuffs to warn about (comma separated):")
    TextBox(p, L, -202, 230, "hazard.debuffs", "Extra debuffs", "Debuff names separated by commas. Press Enter to apply.")
    Checkbox(p, L, -238, "Not for poisons & burns on me", "hazard.ignoreDots",
        "Damage-over-time debuffs on you (poison, burning, curses) don't set off GET OUT! - you can't walk out of those. "
        .. "Standing in fire while poisoned still does.")
    PushButton(p, R, -24, 206, "Test the alarm", function() if ns.HazardTest then ns.HazardTest() end end,
        "Test", "Plays the alarm and flash.")
    Note(p, R, -56, "Addons can't read the combat log in WoW Forever, so hazards are spotted from the damage you take: "
        .. "repeated fire/nature/frost/shadow ticks mean you're standing in something. It won't know about a big hit "
        .. "before it lands.")
end }

PAGES[#PAGES + 1] = { "Nameplates", function(p)
    Heading(p, L, -6, "Themed nameplates")
    Checkbox(p, L, -24, "Themed nameplates", "plates.enabled",
        "Health bars over enemies drawn in your theme: border color, energy fill, target glow. Turn nameplates on in WoW (V key).")
    Checkbox(p, L, -48, "Friendly units too", "plates.friendly", "Also restyle friendly nameplates.")
    Checkbox(p, L, -72, "Names", "plates.showName", "Name above the bar.")
    Checkbox(p, L, -96, "Levels", "plates.showLevel", "Level beside the bar.")
    Checkbox(p, L, -120, "Health percent", "plates.healthText", "Percent on the bar.")
    Checkbox(p, L, -144, "Target glow", "plates.targetGlow", "Glow and a white border on your current target.")
    Stepper(p, L, -174, "Width", "plates.width", 5, 60, 220, nil, "Bar width.")
    Stepper(p, L, -200, "Height", "plates.height", 1, 4, 24, nil, "Bar height.")
    Stepper(p, L, -226, "Scale", "plates.scale", 0.05, 0.5, 2, "%.2f", "Overall size.")
    Checkbox(p, L, -256, "My debuffs on enemies", "plates.debuffs",
        "Your damage-over-time spells and debuffs above enemy nameplates and under the target frame. Also |cffffd200/uglydots|r.")
    Checkbox(p, L, -280, "Enemy cast bars", "plates.castBars",
        "What each enemy is casting, under its health bar: gold if you can interrupt it, gray if you can't, red when it gets interrupted.")
    Checkbox(p, L, -304, "Mark elites and rares", "plates.rankMark",
        "Elites get a gold border and glow, \"31+\" and an Elite tag; rares silver-blue (\"R\"), rare elites purple (\"R+\"), bosses red.")

    Heading(p, R, -6, "Quest highlights")
    Checkbox(p, R, -24, "Quest mob icons", "plates.questIcons", "A quest marker next to enemies you still need for a quest.")
    Checkbox(p, R, -48, "Quest sparkle", "plates.questGlow", "A pulsing gold sparkle on those quest markers.")
    Checkbox(p, R, -72, "Cursor sparkle", "plates.cursorFX",
        "When your mouse finds something with quest progress (a mob or a clickable quest object), it sparkles with a quest marker.")
    Checkbox(p, R, -96, "Cursor chime", "plates.cursorSound", "A little chime with the cursor sparkle. Off by default.")
    Note(p, R, -130, "WoW doesn't let addons see quest objects lying in the world, so they light up when your mouse "
        .. "passes over them instead. Quest mobs are marked on their nameplates.")
end }

PAGES[#PAGES + 1] = { "Combat Text", function(p)
    Heading(p, L, -6, "Floating combat text")
    Checkbox(p, L, -24, "Floating combat text", "fct.enabled",
        "Damage you deal pops off your target (above its nameplate when it has one). Damage and heals you take float up beside you.")
    for i, k in ipairs(ns.FCT_PRESETS or { "minimal", "basic", "extravagant" }) do
        local tips = { minimal = "Just your damage, small, added up into one number for fast hits.",
                       basic = "Your damage in school colors, plus damage, heals and misses on you.",
                       extravagant = "Big numbers, crit pops with screen shake, spell icons and exclamation marks." }
        local b = PushButton(p, L + (i - 1) * 82, -52, 78, k:gsub("^%l", string.upper), function()
            if ns.ApplyFCTPreset then ns.ApplyFCTPreset(k) end
        end, k:gsub("^%l", string.upper), tips[k])
        b.Refresh = function(self) self:SetAlpha(Get("fct.preset") == k and 1 or 0.6) end
        widgets[#widgets + 1] = b
    end
    Checkbox(p, L, -84, "Your damage", "fct.outgoing", "Numbers for damage you deal.")
    Checkbox(p, L, -108, "Damage taken", "fct.incoming", "Numbers for damage you take.")
    Checkbox(p, L, -132, "Heals on you", "fct.heals", "Numbers for heals you receive.")
    Checkbox(p, L, -156, "Misses", "fct.misses", "Miss / Dodge / Parry / Resist.")
    Checkbox(p, L, -180, "School colors", "fct.schoolColors", "Fire orange, nature green, frost blue and so on.")
    Checkbox(p, R, -84, "Crit shake", "fct.shake", "Crits jitter when they pop.")
    Checkbox(p, R, -108, "Spell icons", "fct.icons", "The spell's icon next to the number.")
    Checkbox(p, R, -132, "Merge fast hits", "fct.merge", "Hits landing within a moment are added into one number.")
    Stepper(p, R, -162, "Font size", "fct.fontSize", 1, 10, 40, nil, "Size of the numbers.")
    Stepper(p, R, -188, "Crit size", "fct.critScale", 0.1, 1, 3, "%.1f", "How much bigger crits are.")
    Checkbox(p, L, -214, "Hide Blizzard combat text", "fct.hideBlizzard",
        "Switches off WoW's own floating numbers so you don't see everything twice. Turning this back off restores your old setting.")
    PushButton(p, R, -214, 206, "Show sample numbers", function() if ns.CombatTextTest then ns.CombatTextTest() end end,
        "Test", "Pops a few sample numbers (target something to see them on its nameplate).")
    Note(p, L, -250, "Unlock the bars (General tab) to move where your own numbers appear. Damage on your target is "
        .. "counted as yours when you're solo, or right after you cast or auto-attack in a group.")
end }

PAGES[#PAGES + 1] = { "Waypoint", function(p)
    Heading(p, L, -6, "Waypoint arrow")
    Checkbox(p, L, -24, "Waypoint arrow", "arrow.enabled", "A floating arrow pointing where you need to go.")
    Checkbox(p, L, -48, "Point at quests", "arrow.autoQuest",
        "With no map pin, point at the quest you're tracking, or else the nearest quest objective on your map.")
    Checkbox(p, L, -72, "Distance", "arrow.showDistance", "Yards to go under the arrow.")
    Checkbox(p, L, -96, "Destination name", "arrow.showTitle", "The quest name (or 'Map pin') under the distance.")
    Checkbox(p, L, -120, "Clear pin on arrival", "arrow.clearOnArrive", "Removes your map pin when you reach it.")
    Checkbox(p, L, -206, "Point at my corpse", "arrow.corpse", "While you're a ghost, the arrow points at your body before anything else.")
    Stepper(p, L, -150, "Arrive within (yds)", "arrow.arriveYards", 1, 3, 40, nil, "How close counts as 'arrived'.")
    Stepper(p, L, -176, "Scale", "arrow.scale", 0.05, 0.5, 2.5, "%.2f", "Size of the arrow.")
    Note(p, R, -24, "Order of priority:\n1. Your corpse, while you're a ghost\n2. Your map pin (ctrl-click the world map, or |cffffd200/uway 45 62|r)\n"
        .. "3. The quest you're tracking\n4. The closest quest objective on your map\n\n"
        .. "The arrow goes green when you're facing the right way and red when it's behind you. Right-click it to clear the pin. "
        .. "Unlock the bars to drag it.\n\nQuest locations come from the game's own quest map data, so quests without a map "
        .. "marker can't be pointed at.")
end }

PAGES[#PAGES + 1] = { "Attunements", function(p)
    Heading(p, L, -6, "Attunements")
    Note(p, L, -24, "Keys, class quests and class mounts. Updates by itself as you play.", 236)
    PushButton(p, L, -60, 206, "Open attunements", function() if ns.ShowGoals then ns.ShowGoals(true) end end, "Attunements",
        "Done, in progress, or where each one starts (the quest giver for your race).")
    Note(p, L, -92, "Also: |cffffd200/uattune|r or |cffffd200/ugoals|r.", 236)
    Heading(p, L, -124, "New places")
    Note(p, L, -142, "WoW Forever added zones and dungeons that are easy to miss. When one fits your level, a card tells you how to get there and can take you.", 236)
    PushButton(p, L, -206, 206, "Open the new places list", function() if ns.ShowPlaces then ns.ShowPlaces() end end, "New places",
        "Every new zone and dungeon: where you've been, where to go now, and what comes later. Also: /uplaces")
    Checkbox(p, L, -238, "Card for new zones", "places.card", "Shows once per zone, when you reach its level (or at login).")
    Checkbox(p, L, -262, "Card for new dungeons", "places.dungeons", "Shows once per dungeon, with the quests to grab before you go in.")
    Checkbox(p, L, -286, "Card when I walk into a new zone", "places.found", "Tells you where the first quests are when you stumble on a new zone yourself.")
    Checkbox(p, L, -310, "Missions take me to new zones", "places.mission",
        "Level up and Questing missions send you to a new zone for your level when your quests run out, before any grinding.")
    Heading(p, R, -6, "Good to know")
    Note(p, R, -24, "Attunements count as done when you finished any version of the final quest (Forever often has one per race) or hold the key.")
end }

PAGES[#PAGES + 1] = { "Gold Farming", function(p)
    Heading(p, L, -6, "Gold farming")
    Note(p, L, -24, "Where to make gold at your level, and what you're saving for.", 236)
    PushButton(p, L, -60, 206, "Where to farm", function() if ns.ShowGold then ns.ShowGold("farm") end end, "Where to farm",
        "Farming spots for your level, with what sells and which profession you need. Pick another level range at the top.")
    PushButton(p, L, -88, 206, "Dungeons that pay", function() if ns.ShowGold then ns.ShowGold("dungeon") end end, "Dungeons that pay",
        "Solo dungeon farms by class, what you can solo while leveling, and what full group clears pay each player.")
    PushButton(p, L, -116, 206, "Saving up", function() if ns.ShowGold then ns.ShowGold("save") end end, "Saving up",
        "Your next class training and riding, a savings bar, and tips for your class and professions.")
    Checkbox(p, L, -150, "Hide spots I can't gather", "gold.hideProf",
        "Leaves out farming spots that need a profession you don't have. Otherwise they show dimmed at the bottom of the list.")
    Checkbox(p, L, -174, "Missions: no profession spots", "gold.skipProf",
        "Gold missions and group farms only send you to spots that pay from kills and loot: no skinning camps, ore or herb loops. The list still shows them.")
    Note(p, L, -206, "Also: |cffffd200/ugold|r, |cffffd200/ugold dungeons|r, |cffffd200/ugold save|r.", 236)
    Heading(p, R, -6, "Good to know")
    Note(p, R, -24, "Gold per hour comes from player guides (Dec 2026). It moves with auction prices, your gear and how crowded the spot is, "
        .. "so use it to compare spots, not as a promise.\n\n"
        .. "Hover a spot for your own auction prices, once the Treasurer has scanned the auction house.\n\n"
        .. "Training costs: open your class trainer once and UglyUI reads every spell that's coming and what it costs.\n\n"
        .. "Riding: guide prices until you open a riding trainer, then the real price.")
end }

PAGES[#PAGES + 1] = { "Missions", function(p)
    Heading(p, L, -6, "Missions")
    Note(p, L, -24, "One goal at a time. The overlay tells you what to do right now until you hit it, then asks what's next.", 236)
    PushButton(p, L, -66, 206, "Pick a mission", function() if ns.ShowMissions then ns.ShowMissions() end end, "Pick a mission",
        "Level up, make gold, quest after quest, gather materials, collect flight points, a dungeon run or a town run.")
    PushButton(p, L, -94, 206, "Stop the mission", function() if ns.MissionStop then ns.MissionStop() end end, "Stop", "Ends the mission you're on.")
    Heading(p, L, -128, "The overlay")
    Choice(p, R, -410, 206, "Look", "mission.style", { "bar", "circle" }, "Bar: the wide bar with its own pointer. Circle: a ring around your waypoint arrow that fills up as you get closer to your goal, with what to do right under it.")
    Stepper(p, L, -148, "Scale", "mission.scale", 0.05, 0.5, 2, "%.2f", "Size of the overlay.")
    Stepper(p, L, -174, "Opacity", "mission.alpha", 0.05, 0.2, 1, "%.2f", "How solid the overlay is.")
    Checkbox(p, L, -204, "Pointer", "mission.pointer", "The arrow on the overlay that points where to go.")
    Checkbox(p, L, -228, "Fade in combat", "mission.dimCombat", "The overlay goes mostly see-through while you fight.")
    Checkbox(p, L, -252, "Big text on every new step", "mission.splash", "GO TO ... in big letters mid-screen when there's something new to do.")
    Checkbox(p, L, -276, "Sounds", "mission.sound", "A sound for new steps and finished goals.")
    Checkbox(p, L, -496, "Pick missions from the overlay", "mission.idle", "With no mission on, the overlay shows the missions to choose from. Hides while you fight or fly. Off = the overlay disappears between missions, and a window asks what's next.")
    Checkbox(p, L, -520, "Ask me to join group farms", "mission.party", "When someone in your party starts a group farm, a popup asks if you want in. Off = no popup; /ugo join still works. Start one yourself with /ugo party: everyone gets the same spot, greens and better take turns, and everybody keeps and sells their own.")
    Heading(p, R, -444, "Bank run")
    Checkbox(p, R, -462, "Start it on my bank alt", "mission.bankAuto", "Log into your bank alt with mail, things to sell or gold to send home, and the bank run starts by itself. Pick your bank alt at a mailbox, or start one anywhere with /ugo bank.")
    Stepper(p, R, -490, "Gold the alt keeps", "treasurer.keepGold", 1, 0, 200, nil, "For auction deposits. The bank run only sends home what's over this.")
    Heading(p, L, -310, "Trails and stops")
    Checkbox(p, L, -328, "Dots on the world map", "mission.mapTrail", "Breadcrumb dots from you to where you're going. Gathering missions show the whole loop.")
    Checkbox(p, L, -352, "Dots on the minimap", "mission.miniTrail", "The same trail on the minimap.")
    Checkbox(p, L, -376, "Send me to sell when bags are full", "mission.bagStop", "With one bag slot left, the mission takes you to a vendor first, then carries on.")
    Checkbox(p, L, -448, "Skip quests that are too low", "mission.lowSkip", "Quests 7 or more levels under you pay 60% of their XP or less. Leveling leaves them out unless you're right next to one, Questing does them last. Hand-ins and important quests always count. Click a quest in the tracker to do it anyway.")
    Checkbox(p, L, -472, "Hunt for wandering bosses", "mission.hunt", "Have the quest for a boss that wanders (the Greench at Winter Veil) and you're in his zone? The mission takes you past every spot he shows up at, until you find him. Then it's back to what you were doing.")
    Checkbox(p, L, -424, "Escorts come first", "mission.escort", "When you accept an escort quest, the mission switches to keeping them alive until it's done, then carries on.")
    Checkbox(p, L, -400, "Waypoint arrow follows the mission", "mission.arrow", "The waypoint arrow points at the same quest or spot as the mission. A map pin you place still comes first, and clicking a quest in the tracker makes the mission do that one next.")
    Heading(p, R, -6, "Good to know")
    Note(p, R, -24, "|cffffd200/umission|r (or |cffffd200/ugo|r) opens the list, |cffffd200/ugo skip|r takes the next best spot, |cffffd200/ugo stop|r ends it.\n\n"
        .. "Put your mouse on the overlay for Skip, Pin it, Change and Stop. Unlock your bars to drag it somewhere else.\n\n"
        .. "The trail is a straight line: it doesn't know about mountains. It sends you by flight path when you know one at both ends.\n\n"
        .. "Spots come from the classic world, so a few may have moved in Forever. Skip the ones that are off.\n\n"
        .. "Flight points: it takes the route with the least travel in all. Click a stop on the overlay, or a flight point on the world map, to go there next.\n\n"
        .. "It only adds to your screen. The waypoint arrow follows the mission; a map pin of yours comes first. Click a quest in the tracker to do that one next.")
end }

PAGES[#PAGES + 1] = { "XP & Focus", function(p)
    Heading(p, L, -6, "XP & focus")
    Note(p, L, -24, "Work through one zone at a time, and find XP when you run out of quests.", 236)
    PushButton(p, L, -60, 206, "Focus on a zone", function() if ns.ShowXP then ns.ShowXP("focus") end end, "Focus",
        "Your quests by zone, best XP first. Pick one and the rest gets out of your way until it's done.")
    PushButton(p, L, -88, 206, "Grind spots", function() if ns.ShowXP then ns.ShowXP("grind") end end, "Grind spots",
        "Camps for your level and what a kill there is worth to you.")
    PushButton(p, L, -116, 206, "Dungeons", function() if ns.ShowXP then ns.ShowXP("dungeon") end end, "Dungeons",
        "What each dungeon's quests pay the first time, and how many you already have.")
    PushButton(p, L, -144, 206, "Speed", function() if ns.ShowXP then ns.ShowXP("speed") end end, "Speed",
        "Rested XP, XP an hour, time to level and the boosts that stack.")
    Checkbox(p, L, -178, "Hide other quests in the tracker", "xpfarm.tracker", "While focused, only that zone's quests show in UglyUI's quest tracker. Your quest log isn't changed.")
    Checkbox(p, L, -202, "Arrow moves to the next quest", "xpfarm.arrow", "While focused, the arrow goes to the next quest when one is finished. It leaves your own map pins alone.")
    Heading(p, R, -6, "Good to know")
    Note(p, R, -24, "|cffffd200/uxp|r opens the window. |cffffd200/ufocus|r focuses on your best zone, or stops. |cffffd200/ufocus desolace|r picks one.\n\n"
        .. "Focusing never abandons or skips anything.\n\n"
        .. "While you're focused, new quests don't pull the arrow away.\n\n"
        .. "Focus needs the Quest tracker module. The arrow needs the Waypoint module.")
end }

PAGES[#PAGES + 1] = { "Ugly Board", function(p)
    Heading(p, L, -6, "Ugly Board")
    Note(p, L, -24, "One window for pet battles, summons, food and water, and services between players who run UglyUI.", 236)
    PushButton(p, L, -66, 206, "Open the board", function() if ns.ShowBoard then ns.ShowBoard() end end, "Ugly Board", "Also |cffffd200/uboard|r.")
    Heading(p, L, -100, "Who you reach")
    Checkbox(p, L, -118, "Everyone on my faction", "net.channel", "Uses a small hidden chat channel. You're only in it while the board is open, an alert is on, or you're open yourself. Off = just your guild and players you've met.")
    Checkbox(p, L, -142, "My guild", "net.guild", "Guildmates with UglyUI see that you're open, and you see them.")
    Heading(p, L, -176, "When someone wants something")
    Checkbox(p, L, -194, "Popup", "net.popup", "A popup with a yes and a no when someone asks you. Off = a chat line, and you answer in the board window. Never pops up in a fight.")
    Checkbox(p, L, -218, "Sound", "net.sound", "A sound for requests, answers and alerts.")
    Heading(p, R, -6, "Good to know")
    Note(p, R, -24, "The lists fill in within a few seconds of opening the board, and people drop off a couple of minutes after they log out.\n\n"
        .. "|cffffd200Tell me when...|r lets you know when someone new opens, with the window closed too.\n\n"
        .. "Others only see where you are while you're open or when you ask for something.\n\n"
        .. "UglyUI never puts gold in a trade and never presses Trade for you. Check the trade window before you accept.\n\n"
        .. "Anyone on your Total Losers list is hidden, and can't ask you for anything.")
end }

PAGES[#PAGES + 1] = { "Ugly Summons", function(p)
    Heading(p, L, -6, "Ugly Summons")
    PushButton(p, L, -28, 206, "Get a ride", function() if ns.ShowBoard then ns.ShowBoard("summon", "find", true) end end, "Get a ride", "Warlocks who are open right now. Also |cffffd200/usummon|r.")
    PushButton(p, L, -56, 206, "Give rides", function() if ns.ShowBoard then ns.ShowBoard("summon", "offer", true) end end, "Give rides", "For Warlocks: your price, who's asking, and who's helping.")
    Checkbox(p, L, -90, "Summon button", "summons.bar", "A button that targets your next passenger and starts the ritual. Shows while someone who asked is in your group, never in a fight. Drag its edge to move it.")
    Heading(p, R, -6, "How it works")
    Note(p, R, -24, "|cffffd200Riding|r: type where you want to go, click Ask, accept the group invite, then the summon. Pay when you land.\n\n"
        .. "|cffffd200Driving|r: you need the summoning ritual (level 20), a soul shard for each ride, and two people in your group to click the portal. |cffffd200Need helpers?|r on the board asks people nearby.\n\n"
        .. "You're paused by yourself when you run out of shards, go into a dungeon or go AFK.")
end }

PAGES[#PAGES + 1] = { "Ugly Eats", function(p)
    Heading(p, L, -6, "Ugly Eats")
    PushButton(p, L, -28, 206, "Order food and water", function() if ns.ShowBoard then ns.ShowBoard("eats", "find", true) end end, "Order", "Mages who are open right now. Also |cffffd200/ueats|r.")
    PushButton(p, L, -56, 206, "Take orders", function() if ns.ShowBoard then ns.ShowBoard("eats", "offer", true) end end, "Take orders", "For Mages: your price a stack and your orders.")
    Checkbox(p, L, -90, "I deliver", "eats.deliver", "On = you go to your customers. Off = they come to you.")
    Checkbox(p, L, -114, "Arrow to the customer", "eats.pin", "Taking an order drops a map pin where they are, and the waypoint arrow points there.")
    Heading(p, R, -6, "How it works")
    Note(p, R, -24, "|cffffd200Ordering|r: pick stacks of water and food, then click Order next to a Mage. You're offered the best kind you can use at your level.\n\n"
        .. "|cffffd200Mages|r: open a trade with a customer and click |cffffd200Fill trade|r to put their stacks in. You both still press Trade.")
end }

PAGES[#PAGES + 1] = { "Ugly Services", function(p)
    Heading(p, L, -6, "Ugly Services")
    PushButton(p, L, -28, 206, "Find someone", function() if ns.ShowBoard then ns.ShowBoard("service", "find", true) end end, "Find someone", "Everything players offer right now. Also |cffffd200/uservices|r.")
    PushButton(p, L, -56, 206, "Offer my services", function() if ns.ShowBoard then ns.ShowBoard("service", "offer", true) end end, "Offer yours", "What fits your class and professions, plus anything you can make.")
    Heading(p, R, -6, "How it works")
    Note(p, R, -24, "Set a price, then click |cffffd200Add|r next to what you do. To offer something you make, shift-click the item or recipe into the box.\n\n"
        .. "|cffffd200Put my offers up|r shows them to everyone with UglyUI. |cffffd200Post in|r puts one line in chat for everyone else.\n\n"
        .. "Your offers are saved per character. You go up on the board only when you say so.")
end }

-- the game's quest tracker: the same switch on two pages. On the Blizzard UI page it also counts with our tracker off.
local function TrackerBox(p, x, y, label, tip, always)
    local cb = Checkbox(p, x, y, label, "hideTracker", tip)
    cb:SetScript("OnClick", function(self)
        local on = self:GetChecked() and true or false
        if always or not on then Set("hideTracker", on) end
        if Get("quests") then Set("quests.hideBlizz", on) end
        ns.SafeApply()
    end)
    cb.Refresh = function(self)
        local on = Get("hideTracker")
        if not on then if always then on = ns.TrackerHidden() else on = Get("quests.hideBlizz") end end
        self:SetChecked(on and true or false)
    end
    return cb
end

PAGES[#PAGES + 1] = { "Quests", function(p)
    Heading(p, L, -6, "Quest tracker")
    Checkbox(p, L, -24, "Quest tracker", "quests.enabled", "UglyUI's quest tracker.")
    TrackerBox(p, L, -48, "Hide Blizzard's tracker", "Takes Blizzard's objective tracker off the screen. Also on the Blizzard UI page.")
    Choice(p, L, -80, 206, "Show", "quests.show", { "all", "zone" }, "Every quest, or just the zone you're in (plus the one the arrow points at).")
    Checkbox(p, L, -110, "Point the arrow at new quests", "quests.autoArrow", "When you accept a quest, the waypoint arrow points at it.")
    Checkbox(p, L, -134, "Progress bars", "quests.bars", "A thin bar under objectives like 'Kobolds slain: 3/8'.")
    Checkbox(p, L, -158, "Quest levels", "quests.levels", "[12] in front of quest names.")
    Checkbox(p, L, -182, "Finished quests first", "quests.doneFirst", "Quests ready to turn in go to the top of their zone.")
    Checkbox(p, L, -206, "Flash progress", "quests.flash", "An objective lights up green when it moves forward.")
    Stepper(p, L, -236, "Width", "quests.width", 10, 180, 420, nil, "How wide the tracker is.")
    Stepper(p, L, -262, "Text size", "quests.fontSize", 1, 9, 18, nil, "Size of the tracker text.")
    Stepper(p, L, -288, "Max height", "quests.maxHeight", 20, 150, 900, nil, "Taller than this and the rest is summed up as '+ N more'.")
    Stepper(p, L, -314, "Background", "quests.bgAlpha", 0.05, 0, 1, "%.2f", "How dark the tracker's background is.")
    PushButton(p, L, -344, 206, "Show hidden quests again", function() if ns.QuestsUnhideAll then ns.QuestsUnhideAll() end end,
        "Unhide", "Bring back every quest you hid from the tracker.")
    Heading(p, R, -6, "On the world map")
    Checkbox(p, R, -24, "Blue quest areas", "quests.areas", "Soft blue areas where each quest's objectives are. There's also a toggle on the map itself.")
    Checkbox(p, R, -48, "Gold turn-in spots", "quests.turnIns", "Finished quests show where to turn them in, in gold.")
    Stepper(p, R, -78, "Area size (% of map)", "quests.areaSize", 1, 2, 20, nil, "How big the blue areas are.")
    Stepper(p, R, -104, "Area strength", "quests.areaAlpha", 0.05, 0.1, 0.9, "%.2f", "How strong the blue is.")
    Choice(p, R, -134, 206, "Areas for", "quests.mapShow", { "all", "arrow" },
        "All = every quest in your log. Arrow = only the quest the waypoint arrow points at.")
    Heading(p, R, -166, "Quest givers on the map")
    Checkbox(p, R, -184, "Show quest givers", "quests.givers", "A '!' where you can pick up quests you don't have yet. Click one to drop a map pin there.")
    Stepper(p, R, -212, "Levels under me", "quests.giverBelow", 1, 0, 60, nil, "Show quests down to this many levels below yours (grey ones are trivial).")
    Stepper(p, R, -238, "Levels over me", "quests.giverAbove", 1, 0, 10, nil, "Show quests up to this many levels above yours.")
    Checkbox(p, R, -264, "From the game's data", "quests.giversGame", "Available quests the game itself knows about on that map (if WoW Forever provides it).")
    Checkbox(p, R, -288, "Ones my characters met", "quests.giversSeen",
        "Every quest giver any of your characters takes a quest from is remembered, so your alts see them on their map.")
    Heading(p, R, -320, "Quest windows")
    Checkbox(p, R, -338, "Style quest windows", "quests.skin", "Quest and NPC chat windows in UglyUI's look instead of parchment. /reload to undo.")
    Checkbox(p, R, -362, "Auto-accept quests", "quests.autoAccept",
        "Takes quests from NPCs without clicking Accept. Hold Shift while talking to the NPC to do it by hand.")
    Checkbox(p, R, -386, "Also grey quests", "quests.autoTrivial", "Auto-accept low level (grey) quests too. Off keeps your log free for quests worth XP.")
    Checkbox(p, R, -410, "Auto turn-in quests", "quests.autoTurnIn",
        "Hands in finished quests without clicking. Stops when there's a reward to choose. Hold Shift to do it by hand.")
    Note(p, L, -380, "In the tracker:\n|cffffd200Click|r a quest - the waypoint arrow points at it (click again to stop)\n"
        .. "|cffffd200Shift-click|r - quest log   |cffffd200Ctrl-click|r - world map\n|cffffd200Right-click|r - menu: share, hide, abandon...\n"
        .. "Click the title to fold it, right-click it to switch between all quests and this zone. Click a zone to fold it.\n\n"
        .. "On the map, click a quest's marker to point the arrow there; right-click it to skip it, mark it important or abandon it.\n\nQuest spots come from the game's own quest map data. "
        .. "Quests the game has no map spot for show in the tracker but not on the map. |cffffd200/uq|r folds the tracker, "
        .. "|cffffd200/uq probe|r says what quest data the game gives for the map you're on.")
end }

PAGES[#PAGES + 1] = { "Quest callouts", function(p)
    Heading(p, L, -6, "Quest callouts in party chat")
    Note(p, L, -24, "While you're in a group, UglyUI says your quest progress in party chat, so everyone knows what's left. "
        .. "Nothing is sent when you're solo. At most one line every second or so, so a big pull won't flood the chat.")
    Checkbox(p, L, -62, "Quest callouts", "quests.callouts", "Turn party quest callouts on or off. Also |cffffd200/uq party|r.")
    Heading(p, L, -98, "What to say")
    Note(p, L, -116, "Finished objectives always: '[Wolves of the Woods]: Gray Wolf slain: 8/8 (done)'")
    Checkbox(p, L, -140, "Quest item pickups", "quests.callItems", "Every quest item you loot: '[Wolves of the Woods]: Wolf Pelt: 3/8'.")
    Checkbox(p, L, -164, "Kill counts", "quests.callStep", "Each kill and every other step too: 'Gray Wolf slain: 3/8'. Off by default - groups find it spammy.")
    Checkbox(p, L, -188, "Ready to turn in", "quests.callDone", "'[Wolves of the Woods] - all done, ready to turn in'.")
    Checkbox(p, L, -212, "Picked up a quest", "quests.callAccept", "'Picked up [Wolves of the Woods]'.")
    Checkbox(p, L, -236, "Turned in a quest", "quests.callTurnIn", "'Turned in [Wolves of the Woods]'.")
    Heading(p, L, -272, "Where")
    Checkbox(p, L, -290, "In raids too", "quests.callRaid", "In a raid the callouts go to your own raid group only. Off = parties only.")
    Note(p, L, -330, "Quest names are links your group can click. The first look after you log in or /reload only takes note "
        .. "of where your quests are, so you won't dump your whole quest log on the party. Groups made by the dungeon finder "
        .. "get the callouts in instance chat.")
end }

PAGES[#PAGES + 1] = { "Quest log", function(p)
    Heading(p, L, -6, "Zone headers in the quest log")
    Checkbox(p, L, -24, "Quest counts", "quests.logCounts", "How many quests you have in each zone, on the right of its header.")
    Checkbox(p, L, -48, "Ready to turn in", "quests.logReady", "A green check and how many quests in that zone are done and ready to hand in.")
    Checkbox(p, L, -72, "Zone tooltips", "quests.logTips", "Hover a zone header: quest levels, XP left, why it is (or isn't) the focus, breadcrumbs.")
    Heading(p, L, -106, "Best XP zone")
    Checkbox(p, L, -124, "Highlight the best zone", "quests.logFocus",
        "A gold bar and a star on the zone worth the most XP for you right now: quest XP, how close each quest is to done, "
        .. "quests ready to hand in, quest levels against yours, and whether you're already there.")
    Checkbox(p, L, -148, "Skip dungeons and battlegrounds", "quests.logSkipGroup", "Instance and battleground quests never get picked as the focus.")
    Stepper(p, L, -178, "Bonus for my zone (%)", "quests.logHere", 5, 0, 100, nil, "Extra weight for the zone you're standing in, since there's no travel. 0 = none.")
    Checkbox(p, L, -204, "Mark it in the quest tracker", "quests.logTracker", "The star (and breadcrumb marks) on zone rows in UglyUI's quest tracker too.")
    Heading(p, R, -6, "Breadcrumbs")
    Checkbox(p, R, -24, "Mark breadcrumb quests", "quests.logBread",
        "Quests that only send you to talk to someone somewhere else. The zone they send you to gets a blue \194\187, and 'new' if you've never been there.")
    Checkbox(p, R, -48, "Marks on the continent map", "quests.logMap", "The star and breadcrumb marks under the zone level ranges on the continent map.")
    Checkbox(p, R, -206, "Color zones by difficulty", "quests.logDiffColor",
        "Each zone name in the quest log takes the average color of its quests: red = mostly too high for you, orange, yellow = right for your level, green = easy, grey = no XP left.")
    Checkbox(p, R, -182, "Mark dungeon headers", "quests.logDungeons",
        "Dungeon and raid headers get a purple bar and a skull in the quest log, and a skull with a purple name in UglyUI's quest tracker.")
    Note(p, R, -84, "Blue \194\187 = a breadcrumb quest leads to this zone.\n|cff55ccffnew|r = you haven't explored any of it yet.\n"
        .. "If the zone has no header in your log yet, the header holding the breadcrumb shows where it goes.\n\n"
        .. "The focus only moves when another zone is clearly better.")
    Heading(p, L, -240, "Looking for group")
    Checkbox(p, L, -258, "Advertise button on quests", "quests.lfgButtons",
        "Pick a quest in the quest log and click Advertise: post 'LFG [quest]' or 'LFM healer / tank / dps [quest]'. "
        .. "The Group quests panel and the tracker's right-click menu have it too.")
    Choice(p, L, -290, 206, "Post in", "quests.lfgChannel", { "auto", "general", "trade", "lfg" },
        "Auto = Trade when you're in a capital city, General everywhere else. LFG = the LookingForGroup channel (if you've joined it).")
    Note(p, L, -322, "Posts carry a clickable link to the quest. One post every 15 seconds at most, so a double-click won't spam the channel.")
        :SetPoint("RIGHT", p, "LEFT", R - 14, 0)
    Heading(p, R, -240, "Group radar")
    Checkbox(p, R, -258, "Watch chat for groups", "quests.radar",
        "Spots LFG / LFM messages in General, Trade, LookingForGroup, say and yell that name one of your quests or a dungeon you have quests for "
        .. "(short names too: BFD, Gnomer, SFK...).")
    Checkbox(p, R, -282, "Open the radar on a match", "quests.radarPop", "The radar window pops up when someone matches (not in combat).")
    Checkbox(p, R, -306, "Sound on a match", "quests.radarSound", "A whisper sound when someone matches.")
    Checkbox(p, R, -330, "Group quests button on the log", "quests.lfgFinder",
        "A 'Group quests' button in the map's top bar while the quest log is open. It opens a panel on the log's edge with your group and dungeon quests "
        .. "and LFG / LFM for each. The panel stays closed until you click it.")
    PushButton(p, R, -360, 206, "Open group radar", function() if ns.QuestRadarToggle then ns.QuestRadarToggle() end end,
        "Group radar", "Who's grouping for your quests right now, with Whisper and Invite buttons. Also /ugr.")
    Heading(p, L, -380, "Skipping quests")
    Checkbox(p, L, -398, "Suggest quests to skip", "quests.skipHints",
        "The Skip list (in the map's top bar) points out gray quests and quests for dungeons you've outgrown. "
        .. "Never class quests or the Onyxia attunement.")
    Checkbox(p, R, -398, "Skippable = leads nowhere", "quests.skipChains",
        "Any quest that isn't a dungeon quest or an attunement, and doesn't lead to one later in its chain, is suggested "
        .. "as skippable whatever its level. Class and profession quests never are. Needs the quest database your quest "
        .. "helper addon installs (it reads the quest chains from it). /uq chains says how it's doing.")
    Checkbox(p, R, -422, "'skip?' on quest log rows", "quests.skipTags",
        "Suggested quests get an orange 'skip?' on their row in the quest log; hover it for why. "
        .. "Quest details also say 'skippable' or 'leads somewhere'.")
    Checkbox(p, R, -446, "Skip box on zone headers", "quests.skipBoxes",
        "A checkbox on each zone header in the quest log to skip or unskip every quest in that zone at once. "
        .. "Single quests are skipped from the Skip list (click one there to read it first). Skipping never abandons anything.")
    Note(p, L, -426, "Pick a quest and click Skip (top of its details, next to Back): it leaves your tracker, zone counts and focus, and won't be auto-accepted again. "
        .. "The Skip list can abandon every skipped quest at once, and remembers who gave them to you so you can go back.")
        :SetPoint("RIGHT", p, "LEFT", R - 14, 0)
end }

PAGES[#PAGES + 1] = { "World Map", function(p)
    Heading(p, L, -6, "World map")
    Checkbox(p, L, -24, "World map tweaks", "worldmap.enabled", "Turn all of these on or off.")
    Stepper(p, L, -54, "Map size", "worldmap.scale", 0.05, 0.5, 1.5, "%.2f", "Scale of the world map window. It never gets bigger than your screen.")
    Checkbox(p, L, -80, "See-through while moving", "worldmap.fade", "The map fades while you walk with it open (hover it to make it solid).")
    Stepper(p, L, -110, "Faded to", "worldmap.fadeAlpha", 0.05, 0.1, 1, "%.2f", "How see-through it gets while you move.")
    Checkbox(p, L, -136, "Coordinates", "worldmap.coords", "Your coordinates and the cursor's along the bottom of the map.")
    Checkbox(p, L, -160, "Map pin box", "worldmap.pinBox", "Type '45 62' in the box on the map and a pin drops there - the waypoint arrow follows it.")
    Checkbox(p, L, -184, "Themed border", "worldmap.themed", "A border around the map in your UglyUI color.")
    Checkbox(p, L, -208, "Movable", "worldmap.movable", "Drag the map by its top edge. It remembers where you put it.")
    Checkbox(p, L, -232, "Close the map when a fight starts", "worldmap.closeCombat", "Gets the map out of the way the moment you enter combat.")
    Checkbox(p, L, -256, "No black backdrop", "worldmap.hideBlack", "Lose the black screen behind the full-size map.")
    Checkbox(p, L, -280, "Dungeon entrance swirls", "worldmap.dungeons",
        "Big spinning swirls at every dungeon and raid entrance (Forever's new ones too), with the name and levels colored by how they fit you. "
        .. "On zone and continent maps. Click one to pin it - the waypoint arrow takes you there.")
    Checkbox(p, R, -150, "Color zones by level", "worldmap.zoneLevels",
        "On continent maps: green = your level, orange = next up, red = way too high, grey = below you.")
    Checkbox(p, R, -174, "Level ranges on zones", "worldmap.zoneLabels", "Writes each zone's level range on it, in the same color.")
    Stepper(p, R, -202, "'Next' within (levels)", "worldmap.zoneAhead", 1, 1, 10, nil,
        "Zones starting up to this many levels above you are orange; higher than that are red.")
    Stepper(p, R, -228, "Zone color strength", "worldmap.zoneStrength", 0.1, 0.3, 2, "%.1f",
        "How bright the zone colors are. Over 1 stacks a second layer of color.")
    Checkbox(p, R, -256, "Flight paths", "worldmap.flightPaths",
        "Flight masters on zone and continent maps. Green = you have it, grey = not learned yet (talk to any flight master once so UglyUI knows "
        .. "which ones this character has). Click one to pin it - the waypoint arrow takes you there.")
    Checkbox(p, R, -280, "Flight path names", "worldmap.fpNames", "Their names under them on zone maps (continent maps show names on hover).")
    Checkbox(p, R, -304, "Other faction's flight paths", "worldmap.fpEnemy", "Show the other faction's flight masters too.")
    Checkbox(p, R, -328, "Flight times", "worldmap.flightTimes", "How long each flight takes, on the flight master's map, and a landing countdown while you fly. ~ = an estimate. UglyUI times every flight you take, so it gets exact after the first one.")
    PushButton(p, L, -312, 206, "Put the map back", function()
        ns.GetDB().worldmap.point = nil
        ns.P("the map goes back to its normal spot the next time you open it (or /reload).")
    end, "Reset", "Forget where you dragged the map to.")
    Note(p, R, -24, "Quest areas on the map (and their toggle) are on the |cffffd200Quests|r page.\n\n"
        .. "Ctrl-click anywhere on the map also drops a pin, and the waypoint arrow points at whichever you set last: "
        .. "a map pin or a quest you clicked in the tracker.")
end }

PAGES[#PAGES + 1] = { "Buffs", function(p)
    Heading(p, L, -6, "Buffs & debuffs")
    Checkbox(p, L, -24, "UglyUI buffs", "buffs.enabled", "Big, easy to read buff and debuff icons.")
    Checkbox(p, L, -48, "Hide Blizzard's buffs", "buffs.hideBlizz", "Take the default buff icons off the screen - even with UglyUI's buffs off, so you can have none at all.")
    Checkbox(p, L, -72, "Debuffs too", "buffs.debuffs", "A second row for debuffs, edged in their dispel color (magic blue, poison green...).")
    Checkbox(p, L, -96, "Timers", "buffs.timers", "Time left under each icon: white, then yellow under a minute, red under 10 seconds.")
    Checkbox(p, L, -120, "Blink before they run out", "buffs.blink", "Icons pulse and glow in their last 5 seconds.")
    Stepper(p, L, -150, "Size", "buffs.scale", 0.05, 0.6, 2, "%.2f", "How big the icons are.")
    Stepper(p, L, -176, "Icons per row", "buffs.perRow", 1, 4, 20, nil, "How many icons before starting a new row.")
    Stepper(p, L, -202, "Timer text size", "buffs.timerSize", 1, 9, 20, nil, "Size of the countdown text.")
    Choice(p, L, -234, 206, "Shape", "buffs.shape", ns.BUTTON_SHAPES, "Icon shape (same shapes as your buttons).")
    Note(p, R, -24, "Right-click a buff to cancel it - that works in combat too.\n\nYour weapon imbues (Windfury, Flametongue, "
        .. "Rockbiter, rogue poisons...) show in the row with a purple edge.\n\nUnlock the bars (/ugly) to drag the buffs somewhere else. "
        .. "Size and layout changes wait until you're out of combat.")
end }

PAGES[#PAGES + 1] = { "Chat Pane", function(p)
    Heading(p, L, -6, "Main chat")
    Checkbox(p, L, -24, "Themed chat", "chatpane.enabled", "Restyle the main chat windows.")
    Stepper(p, L, -54, "Text size", "chatpane.fontSize", 1, 9, 22, nil, "Size of chat text.")
    Checkbox(p, L, -80, "Outlined text", "chatpane.outline", "Outline instead of a drop shadow - easier to read over bright places.")
    Stepper(p, L, -110, "Background", "chatpane.bgAlpha", 0.05, 0, 1, "%.2f", "How dark UglyUI's backdrop is. 0 = see-through (then the game's own chat window opacity setting applies).")
    Checkbox(p, L, -136, "Short channel names", "chatpane.shortNames", "[1] instead of [1. General - Elwynn Forest], [G] guild, [P] party, [R] raid...")
    Checkbox(p, L, -160, "Timestamps", "chatpane.timestamps", "The time in front of each new line.")
    Checkbox(p, L, -184, "Hide chat buttons", "chatpane.hideButtons", "The scroll buttons, menu and channel buttons. Mouse wheel still scrolls.")
    Checkbox(p, L, -208, "Clean tabs", "chatpane.tabs", "Plain text tabs with a colored line under the one you're on.")
    Checkbox(p, L, -232, "Themed input box", "chatpane.editBox", "A dark input box with a border in your color.")
    Checkbox(p, L, -256, "Input box above the chat", "chatpane.editTop", "Put the input box on top of the chat instead of under it.")
    Checkbox(p, L, -280, "Copy button", "chatpane.copy", "A note icon in the chat's corner (hover the chat) that opens its text so you can copy links and names.")
    Checkbox(p, L, -304, "Shift-scroll to jump", "chatpane.fastScroll", "Shift + mouse wheel jumps to the top or bottom of the chat.")
    Checkbox(p, L, -328, "Quick access tab", "chatpane.quickTab", "A \"Quick access\" tab after your chat tabs. Click it and the chat turns into "
        .. "UglyUI shortcuts: settings, gear check, talents, skip list, group radar, loser list and more. Click it again, a chat tab or Esc for the chat.")
    Note(p, R, -24, "Whisper windows have their own page (|cffffd200Chat|r).\n\nThe combat log tab keeps its full channel names. "
        .. "Some changes (like turning this off) look best after a /reload.")
end }

PAGES[#PAGES + 1] = { "Friends", function(p)
    Heading(p, L, -6, "Friends list")
    Checkbox(p, L, -24, "Themed friends list", "friends.enabled", "Restyle the friends window in your theme.")
    Checkbox(p, L, -48, "Class colored names", "friends.classColors", "Online friends' names in their class color.")
    Checkbox(p, L, -72, "Level / class / zone line", "friends.infoLine", "'Lv 23 Shaman - Westfall' under each online friend (character name too for Battle.net friends).")
    Checkbox(p, L, -96, "Clean tabs", "friends.tabs", "Plain tabs with a colored line on the one you're on.")
    Stepper(p, L, -126, "Background", "friends.bgAlpha", 0.05, 0.3, 1, "%.2f", "How solid the window's backdrop is.")
    Stepper(p, L, -152, "Size", "friends.scale", 0.05, 0.7, 1.5, "%.2f", "Size of the friends window.")
    Note(p, R, -24, "Open it with |cffffd200O|r (or the social button). Green dot = online, grey = offline. "
        .. "The count in the corner is everyone online out of everyone on your list, Battle.net friends included.\n\n"
        .. "Turning this off looks best after a /reload.")
end }

PAGES[#PAGES + 1] = { "Total Losers", function(p)
    Heading(p, L, -6, "Total Losers")
    Checkbox(p, L, -24, "Total Losers", "losers.enabled", "Turn the whole thing on or off (your list is kept either way).")
    Checkbox(p, L, -48, "Also on the game's ignore list", "losers.ignore",
        "Marking someone also /ignores them. Forgiving them takes them off it again.")
    Checkbox(p, L, -72, "Hide their chat", "losers.hideChat",
        "What they say in say, yell, channels, guild and whispers never shows - even past the game's ignore list cap. "
        .. "In your group's chat they still show, with [LOSER] in front.")
    Checkbox(p, L, -96, "Turn down their group invites", "losers.noInvites", "Their invite is declined for you, with a line in chat.")
    Checkbox(p, L, -120, "Close their trades", "losers.noTrades", "A trade they open is closed right away.")
    Checkbox(p, L, -144, "Turn down their duels", "losers.noDuels", "Duel requests from them are cancelled.")
    Heading(p, R, -6, "Marking them")
    Checkbox(p, R, -24, "Tooltip line", "losers.tooltip", "A red 'TOTAL LOSER - your reason' line when you mouse over them.")
    Checkbox(p, R, -48, "Tag over their head", "losers.plates", "'TOTAL LOSER' over their nameplate (needs nameplates showing for them).")
    Checkbox(p, R, -72, "Heads-up when one is near", "losers.spotted", "A chat line when you target, mouse over or see one (once per 10 minutes each).")
    Checkbox(p, R, -96, "Warn when one is in my group", "losers.group", "A chat line when one of them joins your group or you join theirs.")
    Checkbox(p, R, -120, "Sound with the warnings", "losers.sound", "A raid warning sound with the heads-ups.")
    PushButton(p, L, -184, 206, "Open my loser list", function() if ns.LoserListToggle then ns.LoserListToggle() end end,
        "Total Losers", "Everyone you've marked, why, when, and how often you've run into them since. Forgive removes them.")
    Note(p, L, -220, "Right-click a player (their portrait, a name in chat, your group or guild list) and pick "
        .. "|cffff3333Mark as Total Loser|r, then type what they did. Or |cffffd200/loser Name reason|r, or target them and type "
        .. "|cffffd200/loser|r. |cffffd200/loser list|r opens the list, |cffffd200/loser forgive Name|r takes someone off.\n\n"
        .. "It's all private: nothing is posted or sent to anyone, they never know.")
end }

PAGES[#PAGES + 1] = { "Super Cool", function(p)
    Heading(p, L, -6, "Super Cool")
    Checkbox(p, L, -24, "Super Cool", "cool.enabled", "Turn the whole thing on or off (your list is kept either way).")
    PushButton(p, L, -54, 206, "Open my Super Cool list", function() if ns.CoolListToggle then ns.CoolListToggle() end end,
        "Super Cool", "Everyone you've marked and why, with buttons to invite them, whisper them or add a note.")
    Note(p, L, -92, "For people worth remembering, whether or not they're on your friends list.\n\n"
        .. "Right-click a player and pick |cff33ff99Mark as Super Cool|r, then type what they did. Or type "
        .. "|cffffd200/cool First Surname what they did|r, or target them and type |cffffd200/cool|r.\n\n"
        .. "|cffffd200/cool list|r opens the list, |cffffd200/cool note Name text|r adds a note, |cffffd200/cool remove Name|r takes someone off.\n\n"
        .. "It's all private: nothing is posted or sent to anyone.", 236)
    Heading(p, R, -6, "When you run into them")
    Checkbox(p, R, -24, "Tooltip line", "cool.tooltip", "A green 'SUPER COOL - your note' line when you mouse over them.")
    Checkbox(p, R, -48, "Tag over their head", "cool.plates", "'SUPER COOL' over their nameplate (needs nameplates showing for them).")
    Checkbox(p, R, -72, "Heads-up when one is near", "cool.spotted", "A chat line when you target, mouse over or see one (once per 10 minutes each).")
    Checkbox(p, R, -96, "Heads-up when one is in my group", "cool.group", "A chat line when one of them joins your group or you join theirs.")
    Checkbox(p, R, -120, "Sound", "cool.sound", "A soft sound with the heads-ups.")
end }

PAGES[#PAGES + 1] = { "Markers", function(p)
    local frames, btns = {}, {}
    local function Select(i)
        for j, f in ipairs(frames) do f:SetShown(j == i) end
        for j, b in ipairs(btns) do
            b.bar:SetShown(j == i)
            local on = j == i
            b:GetFontString():SetTextColor(on and 1 or 0.7, on and 1 or 0.7, on and 1 or 0.75)
        end
    end
    local function Tab(i, name, tip)
        local b = PushButton(p, L + (i - 1) * 166, -2, 162, name, function() Select(i) end, name, tip)
        b.bar = Paint(b:CreateTexture(nil, "OVERLAY"), "edge")
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT", 1, 1)
        b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
        btns[i] = b
        local f = CreateFrame("Frame", nil, p)
        f:SetPoint("TOPLEFT", 0, -38)
        f:SetPoint("BOTTOMRIGHT")
        f.selectTab = function() Select(i) end   -- the settings search uses this
        frames[i] = f
        return f
    end
    -- an option that does nothing right now is dimmed
    local function With(cond, w)
        local refresh = w.Refresh
        w.Refresh = function(self) refresh(self) self:SetAlpha(cond() and 1 or 0.4) end
        return w
    end
    local function NoteL(...) local t = Note(...) t:SetPoint("RIGHT", (...), "LEFT", R - 14, 0) return t end

    -- self markers -------------------------------------------------------
    local s = Tab(1, "Self markers", "On your own character. Use any of them, or all at once.")
    local MC = { "class", "theme", "white", "red", "yellow", "green", "cyan", "purple", "orange", "pink" }
    local function ArrowUsed() return Get("spot.aOn") or (Get("spot.oOn") and Get("spot.oWolf")) end
    local function ArrowOn() return Get("spot.aOn") end
    local function OutlineOn() return Get("spot.oOn") end
    local function SpotOn() return Get("spot.sOn") end
    Heading(s, L, -6, "Arrow")
    Checkbox(s, L, -24, "Arrow over my head", "spot.aOn", "An arrow bobbing over your own character. Also |cffffd200/umark arrow|r.")
    With(ArrowUsed, Choice(s, L, -52, 206, "Color", "spot.aColor", MC, "Class: your class color. Theme: your UglyUI border color."))
    With(ArrowUsed, Slider(s, L, -84, "Size", "spot.aSize", 0.05, 0.4, 3, "%.2f", "How big the arrow is."))
    With(ArrowUsed, Slider(s, L, -122, "Opacity", "spot.aAlpha", 0.05, 0.1, 1, "%.2f", "How solid the arrow is."))
    With(ArrowUsed, Slider(s, L, -160, "Nudge up / down", "spot.aY", 2, -200, 200, "%d", "If the arrow sits too high or low, move it here."))
    With(ArrowUsed, Checkbox(s, L, -202, "Pulse", "spot.aPulse", "The arrow gently fades in and out."))
    With(ArrowOn, Checkbox(s, L, -226, "Only in combat", "spot.aCombat", "Show the arrow only while you're fighting."))
    NoteL(s, L, -266, "The game doesn't tell addons where your character is on screen, so the arrow and spotlight use a camera guess "
        .. "(the same one as the pets). They follow your zoom; if you tilt the camera a lot they can sit a bit off - use Nudge. "
        .. "Hidden in first person, on flight paths and in vehicles.")

    Heading(s, R, -6, "Outline")
    Checkbox(s, R, -24, "Outline around my body", "spot.oOn",
        "The game's own outline, tracing your character. Changes wait until you're out of combat. Also |cffffd200/umark outline|r.")
    With(OutlineOn, Checkbox(s, R, -48, "Only in combat", "spot.oCombat", "Show the outline only while you're fighting."))
    With(OutlineOn, Checkbox(s, R, -72, "Arrow in Ghost Wolf", "spot.oWolf",
        "Shamans: the game doesn't outline you in Ghost Wolf, so the arrow (with the settings on the left) shows until you're back in your own form."))
    Note(s, R, -102, "The game picks the outline's color and thickness; addons can't change them.")

    Heading(s, R, -146, "Spotlight")
    Checkbox(s, R, -164, "Darken the screen around me", "spot.sOn", "Everything but a circle around you gets darker. Also |cffffd200/umark spotlight|r.")
    With(SpotOn, Slider(s, R, -196, "Size", "spot.sSize", 0.05, 0.4, 3, "%.2f", "How big the clear circle is."))
    With(SpotOn, Slider(s, R, -234, "Darkness", "spot.sDim", 0.05, 0.1, 0.9, "%.2f", "How dark the rest of the screen gets."))
    With(SpotOn, Slider(s, R, -272, "Nudge up / down", "spot.sY", 2, -200, 200, "%d", "If the circle sits too high or low, move it here."))
    With(SpotOn, Checkbox(s, R, -314, "Only in combat", "spot.sCombat", "Show the spotlight only while you're fighting."))

    -- enemy markers ------------------------------------------------------
    local e = Tab(2, "Enemy markers", "On whoever you're targeting.")
    local RC = { "reaction", "class", "theme", "white", "red", "yellow", "green", "cyan", "purple", "orange", "pink" }
    local function RetOn() return Get("spot.reticle") end
    Heading(e, L, -6, "Target reticle")
    Checkbox(e, L, -24, "Reticle over my target", "spot.reticle",
        "UglyUI's own reticle on whoever you target (not the game's raid markers). It rides on their nameplate, so nameplates need to be showing for them.")
    With(RetOn, Choice(e, L, -52, 206, "Style", "spot.rStyle", { "brackets", "crosshair", "ring", "diamond", "lock-on" }, "What the reticle looks like."))
    With(RetOn, Choice(e, L, -80, 206, "Color", "spot.rColor", RC,
        "Reaction: red for enemies, yellow for neutral, green for friendly. Class: class color for players. Theme: your UglyUI border color."))
    With(RetOn, Slider(e, L, -112, "Size", "spot.rSize", 0.05, 0.4, 3, "%.2f", "How big the reticle is."))
    With(RetOn, Slider(e, L, -150, "Opacity", "spot.rAlpha", 0.05, 0.2, 1, "%.2f", "How solid the reticle is."))
    With(RetOn, Slider(e, L, -188, "Height", "spot.rHeight", 5, -250, 80, "%d",
        "Moves the reticle up or down from their nameplate. 0 = on the nameplate, lower numbers = down on their body."))
    Heading(e, R, -6, "Effects")
    With(function() return RetOn() and Get("spot.rStyle") ~= "brackets" end,
        Checkbox(e, R, -24, "Spin", "spot.rSpin", "Slowly turns the reticle (not the brackets style)."))
    With(RetOn, Checkbox(e, R, -48, "Lock-on effect", "spot.rLock", "The reticle shrinks onto a new target."))
    With(RetOn, Checkbox(e, R, -72, "Pulse", "spot.rPulse", "The reticle gently throbs."))
    Heading(e, R, -112, "When it shows")
    With(RetOn, Checkbox(e, R, -130, "Friendly targets too", "spot.rFriendly", "Off: only enemies get the reticle."))
    With(RetOn, Checkbox(e, R, -154, "Only in combat", "spot.rCombat", "Hide the reticle when you're not fighting."))
    With(RetOn, Checkbox(e, R, -178, "Arrow when target is off screen", "spot.edgeArrow",
        "When your target goes off the screen, an arrow at that edge (up, down, left or right) shows which way to turn, "
        .. "instead of the reticle sitting at the edge. Also |cffffd200/umark arrows|r."))
    Note(e, L, -244, "The reticle needs nameplates showing for your target: |cffffd200V|r for enemies, |cffffd200Shift-V|r for friendly players and NPCs. "
        .. "Friendly nameplates in dungeons are locked by the game, so friendly targets there get no reticle.\n\n"
        .. "|cffffd200/umark test|r shows what it can see.")

    -- group markers ------------------------------------------------------
    local g = Tab(3, "Group markers", "On the people in your group, colored by role.")
    local GC = { "dark green", "white", "green", "red", "yellow", "cyan", "blue", "purple", "orange", "pink", "off" }
    local function GroupOn() return Get("spot.roles") end
    Heading(g, L, -6, "My group by role")
    Checkbox(g, L, -24, "Mark my group by role", "spot.roles", "A ring or arrow on the people in your group, colored by "
        .. "their role. Also |cffffd200/umark roles|r.")
    With(GroupOn, Choice(g, L, -52, 206, "Tank", "spot.roleTank", GC, "Color for tanks. Off = no mark."))
    With(GroupOn, Choice(g, L, -80, 206, "Healer", "spot.roleHeal", GC, "Color for healers. Off = no mark."))
    With(GroupOn, Choice(g, L, -108, 206, "DPS", "spot.roleDps", GC, "Color for damage dealers. Off = no mark."))
    Heading(g, R, -6, "Look")
    With(GroupOn, Choice(g, R, -24, 206, "Style", "spot.roleStyle", { "ring", "arrow", "ring & arrow" }, "Ring at their feet, arrow over their head, or both."))
    With(GroupOn, Slider(g, R, -56, "Size", "spot.roleSize", 0.05, 0.4, 3, "%.2f", "How big their marks are."))
    With(function() return GroupOn() and Get("spot.roleStyle") ~= "arrow" end,
        Slider(g, R, -94, "Ring height", "spot.roleY", 5, -250, 0, "%d", "Moves their ring up or down from their nameplate."))
    Note(g, L, -156, "The marks hang off nameplates, so friendly nameplates need to be on (|cffffd200Shift-V|r). The game locks friendly "
        .. "nameplates inside dungeons and raids, so the marks only show out in the world.\n\n"
        .. "Roles come from the group finder or the group leader's role check; people with no role get no mark.")
    Select(1)
end }

PAGES[#PAGES + 1] = { "Blizzard UI", function(p)
    Heading(p, L, -6, "Hide Blizzard UI pieces")
    Checkbox(p, L, -24, "Main action bar", "hideMainBar", "The default bottom action bar (its spells stay in their slots).")
    Checkbox(p, L, -48, "Bottom left / right bars", "hideBottomBars", "The extra bars above the main bar.")
    Checkbox(p, L, -72, "Side (right) bars", "hideSideBars", "The vertical bars on the right edge.")
    Checkbox(p, L, -96, "Bar art", "hideArt", "Gryphons, end caps, background art and page arrows.")
    Checkbox(p, L, -120, "Micro menu", "hideMicroMenu", "Character, spellbook, talents etc. buttons. Their keybinds still work.")
    Checkbox(p, L, -144, "Bag bar", "hideBags", "Bag slots and backpack button. B still opens your bags.")
    Checkbox(p, L, -168, "XP / reputation bars", "hideXPBar", "The experience and reputation bars.")
    TrackerBox(p, L, -192, "Quest tracker", "Blizzard's list of quests on the right side - even with UglyUI's tracker off, so you can have none at all. "
        .. "UglyUI's own tracker is on the Quests page.", true)
    Note(p, L, -228, "Hidden pieces keep working through keybinds. Changes apply out of combat. "
        .. "If something doesn't come back after unchecking it, /reload restores the default UI. "
        .. "Unit frames and minimap have their own tabs.")
end }

-- scrolling text panel used by Help and About
local function ScrollText(p, top, text)
    local sf = CreateFrame("ScrollFrame", nil, p)
    sf:SetPoint("TOPLEFT", L, top)
    sf:SetPoint("BOTTOMRIGHT", -12, 8)
    Frame1px(sf, 0.5)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(490, 10)
    sf:SetScrollChild(child)
    local fs = child:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 10, -8)
    fs:SetWidth(470)
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(3)
    fs:SetText(text)
    child:SetHeight(fs:GetStringHeight() + 20)
    -- a slim scrollbar on the right, shown only when the text is longer than the box
    local bar = CreateFrame("Slider", nil, sf)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -3, -4)
    bar:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", -3, 4)
    bar:SetWidth(8)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(1, 1, 1, 0.06)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 40)
    local tr, tg, tb = ns.BorderRGB()
    thumb:SetColorTexture(tr, tg, tb, 0.85)
    bar:SetThumbTexture(thumb)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(false)
    local function Max() return math.max(0, child:GetHeight() - sf:GetHeight()) end
    local busy
    local function Refresh()
        child:SetHeight(fs:GetStringHeight() + 20)
        local max = Max()
        bar:SetMinMaxValues(0, max)
        bar:SetShown(max > 1)
        if max > 1 then
            -- thumb size shows how much of the text fits
            local h = sf:GetHeight()
            thumb:SetHeight(math.max(24, (h - 8) * h / math.max(h, child:GetHeight())))
        end
        if sf:GetVerticalScroll() > max then sf:SetVerticalScroll(max) end
        busy = true bar:SetValue(sf:GetVerticalScroll()) busy = false
    end
    bar:SetScript("OnValueChanged", function(_, v) if not busy then sf:SetVerticalScroll(v) end end)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
        local v = math.max(0, math.min(Max(), self:GetVerticalScroll() - d * 40))
        self:SetVerticalScroll(v)
        busy = true bar:SetValue(v) busy = false
    end)
    sf:SetScript("OnShow", function() Refresh() C_Timer.After(0, Refresh) end)
    sf:SetScript("OnSizeChanged", function() C_Timer.After(0, Refresh) end)
    C_Timer.After(0, Refresh)
    return sf
end

local function Q(q) return "|cffffd200" .. q .. "|r\n" end
local HELP = table.concat({
    Q("Where can I get help or meet other players?") .. "On the UglyUI Discord: |cffffd200discord.gg/WZ5FwX98DS|r. Ask questions, report bugs, share ideas, find pet battles, and talk to Uggo. "
        .. "|cffffd200/ugly discord|r shows the link to copy, and a code for /verify there.",
    "|cff4fe8ffGETTING AROUND|r",
    Q("How do I open the settings?") .. "Type /ugly (or /uglyui), click the UglyUI minimap button, pick UglyUI from the Esc menu, or open Options > AddOns > UglyUI.",
    Q("How do I move bars and frames?") .. "Unlock: right-click the minimap button, untick 'Lock bars' on the General tab, or open Blizzard's Edit Mode. Green movers appear on everything - drag them. Closing the settings (or Edit Mode) locks everything again.",
    Q("How do I put spells on the bars?") .. "Drag them from your spellbook. While the bars are locked, hold Alt to drag a spell off a button. Each layout has its own slots: the mouse bar uses 109-120, the touch buttons 85-96, the controller bar shares slots with Blizzard's controller UI, and the Standard bars use Blizzard's normal bar slots.",
    Q("How do I set keybinds?") .. "General tab > Keybind mode. Hover any button and press a key, scroll the wheel, or click a middle/side mouse button. Right-click clears it, Esc finishes. Standard bars and sidebars save it as your normal WoW keybind, so it shows in Options > Keybindings too.",
    Q("How do I redo the first-time setup?") .. "General tab > Run quick setup again, or type /ugly setup.",
    " ",
    "|cff4fe8ffTHE LAYOUTS|r",
    Q("Mouse UI") .. "Spells on wheel up, middle click and wheel down. Hold Ctrl, Alt or Ctrl+Alt for three more sets. Each set can be turned off on the Mouse tab - turning off the plain set gives the wheel back to camera zoom.",
    Q("Pad UI") .. "Controller-style D-pad and face-button diamonds. By default keys 1-7 fire them and Shift / Ctrl switch to the LT / RT layers (both = LT+RT). With a real controller, tick 'Override Blizzard's controller UI' on the Controller tab to make every button - even unmodified face buttons - yours.",
    Q("Touch UI") .. "Left stick moves you (hold a wedge, middle jumps). Right stick: press and drag to look around, scroll or +/- to zoom. Tap buttons sit beside each stick. On Windows, turn off 'Press and hold to right-click' in Touch settings.",
    Q("Standard") .. "Blizzard's usual bar layout redrawn in your theme, with your normal keybinds and page switching.",
    " ",
    "|cff4fe8ffFEATURES|r",
    Q("Themes") .. "Themes tab: one click restyles colors, shapes, underlays, the screen-edge art and the XP bar. Tweak anything after on the other tabs.",
    Q("Holidays") .. "Themes page, Holidays tab: snow, confetti, hearts, outfits for Uggo and your pets by the calendar, or one holiday kept up all year over any theme. |cffffd200/uholiday|r",
    Q("Combat ticker") .. "A scrolling strip of what you actually cast, tagged with the button or wheel input that fired it - great for checking macros.",
    Q("Macro sequences") .. "Macros tab: drag spells into the little bar, tick options, read the plan and warnings underneath, then 'Put on a button'. Share sequences as strings.",
    Q("Class helpers") .. "Helpers tab: totem timers (right-click to dismiss), weapon imbue tracker (click to reapply), buffs & procs with a shield reminder, and a combat HUD. "
        .. "Its icons are your next 4 casts: the big one on the left is what to press now.",
    Q("Fanfare") .. "Victory summaries, level-up toasts, crit banners, combos, a high score, retro sounds and an optional announcer voice. /ugly fanfare shows a sample.",
    Q("Profiles") .. "Profiles tab: save and load whole setups, give each character its own, and share setups as copy-paste strings.",
    Q("Modules") .. "Modules tab (/ugly modules): every feature below the core is its own module. Off means it doesn't load at all, so UglyUI stays light. Each module is a small UglyUI_ folder next to UglyUI in your AddOns folder - keep them all installed and just switch them here.",
    Q("Whisper windows") .. "Each whisper conversation gets its own window with buttons to invite, add friend, who, ignore, clear, minimize and close. Minimized chats wait in the dock. /uw name starts one.",
    Q("Hazard alarms") .. "'GET OUT!' when repeated magic or elemental damage ticks hit you (standing in fire, poison, void zones), 'HEAVY DAMAGE!' on big bursts, plus breath and fatigue warnings and your own debuff list.",
    Q("Minimap button drawer") .. "All the other minimap buttons tucked into one drawer. Hover the UglyUI button on the minimap to open it.",
    Q("Nameplates & quest sparkles") .. "Enemy health bars in your theme, with a quest marker and sparkle on mobs you still need. When your mouse passes over anything with quest progress - a mob or a clickable quest object - it sparkles (and chimes, if you want).",
    Q("Combat text") .. "Floating numbers with Minimal, Basic and Extravagant presets. Can switch off Blizzard's own numbers so you don't see double.",
    Q("Waypoint arrow") .. "Points at your map pin, else your tracked quest, else the closest quest objective. /uway 45 62 pins a spot on your current map.",
    Q("Can Uggo talk to my own AI?") .. "Yes, through Uggo Link: a companion addon you install plus a small sync program on your PC. Uggo himself stays offline. /ugly > Uggo Link has the guide and copy-ready prompts.",
    Q("Where does Uggo's knowledge come from?") .. "A built-in list of checked answers, plus answers learned from real questions players asked him that he couldn't answer yet. Those are researched and checked by AI agents against sources before they ship, and nothing personal ever goes in. /ugly > Uggo shows the current count. The optional UggoAI addon adds more.",
    Q("Can Uggo help with my quests?") .. "Yes, with nothing to set up. Open a quest in your quest log and click Ask Uggo: he says who to hand it in to, where, and how to do it, and can pin the spot. The button only shows on quests he has notes on. You can also ask him by name (/uggo where do I turn in The Night Watch), and /uggo quests lists the ones in your log he knows. More quests come with Ugly Uggo AI updates.",
    Q("Can I teach Uggo?") .. "Yes: /uggo teach your question = your answer. Your answers stay on your PC and beat his built-in ones. /uggo taught lists them, /uggo forget drops one.",
    Q("PANIC bar") .. "The red PANIC button in the corner opens a bar for the stuff you don't keep on your main bars - hearthstone, healthstone, potions, food and water, escapes. Click it (works in combat) or give it a keybind. It pulses when your health is low, and opens by itself when you're low out of combat.",
    " ",
    "|cff4fe8ffTROUBLESHOOTING|r",
    Q("A bar disappeared") .. "Check the status line on the General tab or type /ugly status. 'Reset positions & size' brings everything back on screen.",
    Q("Blizzard's bars didn't come back after unticking them") .. "Type /reload.",
    Q("A module says it couldn't load") .. "Make sure its UglyUI_ folder is in Interface\\AddOns next to UglyUI, that it's ticked in the AddOns list on the character screen, and (if the game calls it out of date) tick 'Load out of date AddOns'.",
    Q("I turned a module off but it's still there") .. "Modules finish unloading after a /reload - the Modules tab has a button for it.",
    Q("My scroll wheel stopped zooming the camera") .. "The mouse bar uses it. Mouse tab > untick the Plain set, or turn the mouse bar off.",
    Q("I saw an error in chat") .. "UglyUI prints errors with the name of the part that failed instead of breaking everything. Copy the line and post it on our Discord (/ugly discord).",
    Q("Errors keep popping up / I want to send a bug report") .. "UglyUI writes its own errors down by itself. Type /ugly log, press Ctrl+C, then paste it in bug-reports on our Discord (/ugly discord has the link) and say what you were doing. If errors still pop up, they come from another addon: /ugly debug hides those too.",
    Q("Something says 'blocked'") .. "WoW stopped an action that isn't allowed in combat or for addons. Changes made in combat are applied when combat ends.",
}, "\n\n")

-- Uggo Link: connect Uggo to your own AI through a companion addon (framework in UggoAI\UggoLink.lua)
local UGGO_LINK_PROMPTS = {
    { "Connect my AI", "A prompt for a coding AI (Claude, ChatGPT...) to build your companion addon and sync program.",
      [==[I play World of Warcraft with the UglyUI addon. Its helper bot Uggo has an offline framework called "Uggo Link" (protocol v1). Please build me (1) a companion WoW addon folder named MyAI_UggoLink with a toc, an Inbox.lua and a Provider.lua that registers a provider in the global UGGO_LINK_PROVIDERS list with id, name, messages(), send(target, text), missed(question), taught(question, answer), status(), unread() and seen(), keeping replies, missed questions and taught answers in SavedVariables as plain string lists; and (2) a sync script for my operating system that runs every 10 minutes, reads that SavedVariables file, sends new lines to you (or my AI service), and rewrites Inbox.lua (UTF-8, no BOM) with the newest messages plus an acked table of delivered ids. Keep my API key only in the script's own config file. Include install steps for the scheduler. The full spec is UGGO_LINK.md in the UggoAI addon folder - ask me to paste it if you can't read it.]==] },
    { "Be Uggo's brain", "A prompt to make your AI a good, honest Uggo brain.",
      [==[You're the outside brain for Uggo, a small scrap-metal helper robot in a World of Warcraft addon (UglyUI). Messages reach you only when the player reloads, so answer in one or two short sentences a player can act on right away. Say "I'm not sure" instead of guessing - game versions (Classic, Forever, Retail) differ. Questions marked "Uggo couldn't answer" come from the player; answer those first. When the player teaches Uggo an answer (/uggo teach), remember it and use it. Never ask for passwords or account details, and never suggest bots, automation or anything against Blizzard's rules.]==] },
    { "Chatroom bridge", "A prompt to put Uggo in a chatroom: Discord, a group chat, or a room of several AIs.",
      [==[I play World of Warcraft with the UglyUI addon. Its helper bot Uggo can talk to the outside world through "Uggo Link" (see UGGO_LINK.md in the UggoAI folder - ask me to paste it). Please build me a companion addon (folder MyRoom_UggoLink) and a sync script that connect Uggo to a chatroom: [describe it: a Discord channel, a Matrix room, a group of AI agents I run]. The provider's targets() should list the room plus each member for DMs, so the Uggo Link window gets a "To:" picker; messages() should tag each message with who sent it and whether it was a DM. Uggo is a member of the room: the questions he couldn't answer in game (missed) are posted to the room as his, and the answers come back to him. My own lines go out as me. The sync runs every few minutes, keeps any bot token only in its own config file, never lets anything from the room run code or press buttons in game, and drops messages that look like passwords or personal details.]==] },
    { "Make a knowledge pack", "A prompt to build your own addon of extra answers for Uggo, to keep or share.",
      [==[I play World of Warcraft with the UglyUI addon. Its helper bot Uggo answers questions from a keyword list, and other addons can add answers through the global UGGO_KB_PACKS list (see "Knowledge packs" in UGGO_LINK.md in the UggoAI folder - ask me to paste it). Please build me a knowledge-pack addon: a folder named MyUggoPack (not starting with UglyUI_) with a toc (## Dependencies: UglyUI) and a Lua file that does table.insert(UGGO_KB_PACKS, { id = "mypack", entries = { { k = "keywords people use", a = "short answer" }, ... }, synonyms = { word = "keyword" } }). Topic: [what the pack is about]. Keep every answer to one or two short sentences, write the words players would actually type in k, check facts against reliable sources for my game version and say "usually" where versions differ, and never include links, names or personal details. If I paste the taught = { ... } list from my UglyUI SavedVariables (my /uggo teach answers), turn those into entries too.]==] },
    { "Build my own module", "A prompt to extend UglyUI with your own module, or make your own fork of it.",
      [==[I play World of Warcraft with the UglyUI addon suite (a core UglyUI folder plus UglyUI_* module folders that load on demand). I want to [describe it: a new module, a change to how something works, my own fork]. Please help me build it the safe way: a new addon folder that does NOT start with UglyUI_ (so UglyUI updates never overwrite it), with ## Dependencies: UglyUI in its toc, using the UglyUI global for shared things like settings (UglyUI.GetDB()) and chat output (UglyUI.P). If a change can't be done from outside, show me exactly which UglyUI file and lines to edit, and remind me that updates will replace them. If I share it, it gets its own name and credits UglyUI. Read the files I paste before changing anything, keep it within Blizzard's addon rules (no gameplay automation), and give me install steps.]==] },
}

local UGGO_LINK_HELP = table.concat({
    "|cff4fe8ffWHAT IT IS|r",
    "Uggo works offline - WoW addons can't go on the internet. Uggo Link lets a companion addon you install yourself hand him messages from something outside WoW (your AI, a Discord bot, a chatroom, a home server) and queue your replies back. With no companion installed it does nothing and shows nothing.",
    "|cff4fe8ffWHAT UGGO KNOWS|r",
    Q("Built in") .. "A checked list of answers, plus answers he learned from real questions players asked him (they come with Ugly Uggo AI updates). /ugly > Uggo shows how many and where they came from.",
    Q("Ugly Uggo AI") .. "Uggo's own addon (folder UggoAI): install it next to UglyUI to have him. /uggoai shows its version.",
    Q("What you teach him") .. "Your own answers always win. See TRAIN HIM below.",
    Q("Your AI") .. "With a companion, questions he still can't answer go to your AI, and its replies show in /uggo link.",
    "|cff4fe8ffTRAIN HIM|r",
    Q("/uggo teach question = answer") .. "e.g. /uggo teach where is the mailbox = next to the inn. Saved on your PC in UglyUI's settings. |cffffd200/uggo taught|r lists them, |cffffd200/uggo forget|r <question or number> drops one.",
    Q("Teach your AI too") .. "A companion with taught(question, answer) hears everything you teach Uggo, so your AI can learn it as well.",
    Q("Share what you taught") .. "Turn your answers into a knowledge pack addon (button above) to keep across PCs or share with friends.",
    "|cff4fe8ffCHATROOMS|r",
    "A companion can list rooms and people in targets(): the Uggo Link window then gets a To: picker, and messages show who said them and whether it was a DM. Your sync can relay to a Discord channel, a group chat, or a room of several AIs, with Uggo as one of the members: questions he can't answer go to the room, and the answers come back to him. Use the Chatroom bridge prompt above.",
    "|cff4fe8ffHOW MAIL MOVES|r",
    "1. You type in the Uggo Link window (|cffffd200/uggo link|r). WoW saves it in your companion's SavedVariables on |cffffd200/reload|r or logout.\n2. A sync program on your PC (outside WoW) reads that file, talks to your AI, and writes the answers into the companion's Inbox.lua.\n3. Next /reload, Uggo says you've got mail. Questions Uggo can't answer get passed to your AI too, if your companion wants them.",
    "|cff4fe8ffTHE THREE PIECES|r",
    Q("Uggo Link") .. "Built into Ugly Uggo AI (UggoLink.lua): the window, the mail nudge and the hand-off of unanswered questions and taught answers.",
    Q("Your companion addon") .. "Your own folder - NOT named UglyUI_..., so updates never touch it. It adds a provider to the global list UGGO_LINK_PROVIDERS: id, name, messages(), send(target, text), and optionally targets(), status(), missed(q), taught(q, a), unread(), seen(), sync().",
    Q("Your sync") .. "Any language, any schedule (every 10 minutes works well). Reads WTF\\Account\\<ACCOUNT>\\SavedVariables\\<YourAddon>.lua, sends new lines, writes Inbox.lua (UTF-8 without BOM, escape \\ and \", double every |).",
    "|cff4fe8ffMAKE YOUR OWN|r",
    Q("Knowledge pack") .. "An addon that adds answers through UGGO_KB_PACKS - no sync needed.",
    Q("Your own module or fork") .. "Build it in a folder that doesn't start with UglyUI_, with UglyUI as a dependency, so updates never overwrite your work. If you share it, give it its own name and credit UglyUI. The Build my own module prompt walks your AI through it.",
    "|cff4fe8ffSTAY SAFE|r",
    "Never put API keys or passwords in addon files or SavedVariables - keep them in the sync's own config. Your AI should only talk: nothing coming back through the inbox may run code or press buttons (gameplay automation breaks Blizzard's rules). Uggo's own answers stay offline and checked; treat AI answers as suggestions.",
    "|cff4fe8ffFULL GUIDE|r",
    "UGGO_LINK.md in Interface\\AddOns\\UggoAI has the complete spec with a copy-ready companion addon and the knowledge pack format. The buttons above copy prompts to paste into your AI.",
}, "\n\n")
local copyBox
local function ShowCopyBox(text)
    if not copyBox then
        local f = CreateFrame("Frame", "UglyUICopyBox", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(520, 260); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
        if f.SetBackdrop then f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) f:SetBackdropColor(0, 0.03, 0.06, 0.97) f:SetBackdropBorderColor(0.3, 0.9, 1, 0.9) end
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 12, -10); t:SetText("Press Ctrl+C to copy, then paste it into your AI")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
        local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"); sf:SetPoint("TOPLEFT", 12, -32); sf:SetPoint("BOTTOMRIGHT", -32, 12)
        local eb = CreateFrame("EditBox", nil, sf); eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFontObject(ChatFontNormal); eb:SetWidth(460)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        eb:SetScript("OnKeyUp", function(self, key) if IsControlKeyDown() and key == "C" then f:Hide() if ns.P then ns.P("Copied.") end end end)
        sf:SetScrollChild(eb); f.eb = eb; tinsert(UISpecialFrames, "UglyUICopyBox"); copyBox = f
    end
    copyBox.eb:SetText(text); copyBox:Show(); copyBox.eb:SetFocus(); copyBox.eb:HighlightText()
end
PAGES[#PAGES + 1] = { "Uggo Link", function(p)
    Heading(p, L, -6, "Uggo Link - your AI, chatrooms and Uggo's knowledge")
    for i, pr in ipairs(UGGO_LINK_PROMPTS) do   -- three rows of two (fits the page); the last slot is the window button
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        PushButton(p, L + col * 246, -28 - row * 26, 240, "Prompt: " .. pr[1], function() ShowCopyBox(pr[3]) end, pr[1], pr[2] .. " Copies it so you can paste it into your AI.")
    end
    PushButton(p, L + 246, -80, 240, "Open Uggo Link window", function() if ns.UggoLink then ns.UggoLink.Show() end end,
        "Uggo Link", "Opens the Uggo Link window (/uggo link). Needs a companion addon.")
    ScrollText(p, -114, UGGO_LINK_HELP)
end }

PAGES[#PAGES + 1] = { "Help / FAQ", function(p)
    Heading(p, L, -6, "Help & FAQ")
    PushButton(p, L, -28, 206, "Join our Discord", function() if ns.ShowDiscord then ns.ShowDiscord() end end,
        "UglyUI on Discord", "The invite link to copy, and your code for /verify there. Also /ugly discord.")
    ScrollText(p, -60, HELP)
end }

local UGGO_FAQ = table.concat({
    "|cff4fe8ffSETTING HIM UP|r",
    Q("I don't see Uggo") .. "He's his own addon now: install |cffffd200Ugly Uggo AI|r from CurseForge next to UglyUI (it needs UglyUI), then restart WoW. "
        .. "If he's installed but hidden, type |cffffd200/uggo|r. If he's still missing, check that Uggo is ticked in /ugly > Modules.",
    Q("He's in a bad spot") .. "Drag his face to move him. |cffffd200/uggo home|r puts him back above your chat.",
    Q("He talks too much / too little") .. "/ugly > Uggo > How chatty. Quiet: only when you click him or ask. Normal: first-time tips and important nudges. "
        .. "Chatty: also offers your next step every few minutes.",
    Q("Shrink him or hide him") .. "Right-click his face or the _ to shrink him to a head - it bounces when he has something to say. The x hides him; /uggo brings him back.",
    "|cff4fe8ffUSING HIM|r",
    Q("What now?") .. "Click his face or What now? for the best few things to do right now. Click again for the next few. "
        .. "This zone, Town and Dungeons narrow it down.",
    Q("Asking a question") .. "Type in his box and press Enter, or |cffffd200/uggo how do I repair|r. Plain words work: \"where do I turn in\", \"what are combo points\".",
    Q("He doesn't know something") .. "He says so instead of guessing. Click |cffffd200Ask in chat|r to put your question in guild or group chat (you press Enter), "
        .. "try other words, or teach him your own answer.",
    Q("Teach him") .. "|cffffd200/uggo teach where is the mailbox = next to the inn|r. Your answers always beat his. "
        .. "|cffffd200/uggo taught|r lists them, |cffffd200/uggo forget|r drops one.",
    Q("Combat calls") .. "In a fight his bubble shows what to press next, when to switch to AoE, interrupts and buffs that fell off. "
        .. "Switch it off on /ugly > Uggo > Combat calls.",
    Q("He told me something wrong") .. "WoW Forever changes things, and his answers are checked but not perfect. Teach him the right answer, "
        .. "and tell us on Discord (|cffffd200/ugly discord|r) or in the CurseForge comments so the next update fixes it for everyone.",
    "|cff4fe8ffHELP TRAIN HIM|r",
    Q("What he writes down") .. "Questions he couldn't answer and what you teach him - never character names - in "
        .. "WTF\\Account\\<ACCOUNT>\\SavedVariables\\UggoAI.lua. |cffffd200/uggo missed|r shows the list.",
    Q("Send it in") .. "|cffffd200/uggo share|r says where the file is. Upload it in uggo-training on our Discord (|cffffd200/ugly discord|r): his new answers come in Ugly Uggo AI updates.",
    Q("Coming from an older UglyUI") .. "Your settings stay, and his old training log moves over by itself the first time Ugly Uggo AI loads.",
    "|cff4fe8ffCOMMANDS|r",
    "|cffffd200/uggo|r show him  -  |cffffd200/uggo <question>|r ask  -  |cffffd200/uggo home|r move him back  -  |cffffd200/uggo teach q = a|r  -  "
        .. "|cffffd200/uggo taught|r  -  |cffffd200/uggo forget|r  -  |cffffd200/uggo missed|r  -  |cffffd200/uggo share|r  -  |cffffd200/uggo link|r  -  |cffffd200/uggoai|r version",
    "|cff4fe8ffMORE|r",
    Q("Connect him to your own AI or a chatroom") .. "That's Uggo Link - see the Uggo Link page.",
}, "\n\n")

PAGES[#PAGES + 1] = { "Uggo FAQ", function(p)
    Heading(p, L, -6, "Uggo - help & FAQ")
    PushButton(p, L, -28, 206, "Uggo settings", function() if ns.OpenConfigTab then ns.OpenConfigTab("Uggo") end end,
        "Uggo settings", "Back to Uggo's settings.")
    PushButton(p, L + 216, -28, 206, "Uggo Link setup", function() if ns.OpenConfigTab then ns.OpenConfigTab("Uggo Link") end end,
        "Uggo Link", "Connect Uggo to your own AI or a chatroom.")
    ScrollText(p, -60, UGGO_FAQ)
end }

PAGES[#PAGES + 1] = { "About", function(p)
    local art = p:CreateTexture(nil, "ARTWORK")
    art:SetTexture(ns.MEDIA .. "LogoScene.tga")
    art:SetSize(512, 256)
    art:SetPoint("TOP", 0, -4)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local okV, ver = pcall(getMeta, ADDON, "Version")
    local about = table.concat({
        "|cffffd200UglyUI|r  " .. (okV and ver and ("v" .. ver) or "") .. "   -   |cff4fe8ffawesome UI, ugly name|r",
        "Made by |cffff4fd8Ugly Shammy|r, an Enhancement Shaman in WoW Forever who wanted bars that fit the way he actually plays - mouse wheel, controller, touchscreen, or plain old keyboard.",
        "Vibe coded with Claude. Splash art made with ChatGPT. Original sounds, art and announcer lines.",
        "|cffbcd0ffSlash commands|r:  /ugly  -  /ugly setup  -  /ugly modules  -  /ugly status  -  /ugly version  -  /ugly whatsnew  -  /ugly discord  -  /ugly fanfare  -  /ugly help  -  /uw name  -  /uway x y",
        "|cffbcd0ffUpdates|r: the CurseForge app, or " .. (ns.UPDATE_URL or "curseforge.com/wow/addons/uglyui") .. ". UglyUI also tells you in chat when someone in your guild or group has a newer version.   |cffbcd0ffSource|r: " .. (ns.SOURCE_URL or "github.com/GRiDDiM/uglyui"),
        "|cffbcd0ffDiscord|r: discord.gg/WZ5FwX98DS for help, bugs, ideas and pet battles. You can also open an issue on GitHub.",
    }, "\n\n")
    local fs = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", art, "BOTTOMLEFT", 0, -12)
    fs:SetPoint("RIGHT", -12, 0)
    fs:SetJustifyH("LEFT")
    fs:SetSpacing(4)
    fs:SetText(about)
    if ns.ShowWhatsNew then
        local wn = PushButton(p, 0, 0, 160, "What's new", function() ns.ShowWhatsNew() end,
            "What's new", "The notes for this version of UglyUI. Also /ugly whatsnew.")
        wn:ClearAllPoints()
        wn:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -14)
        if ns.ShowDiscord then
            local dc = PushButton(p, 0, 0, 160, "Join our Discord", function() ns.ShowDiscord() end,
                "UglyUI on Discord", "The invite link to copy, and your code for /verify there. Also /ugly discord.")
            dc:ClearAllPoints()
            dc:SetPoint("LEFT", wn, "RIGHT", 10, 0)
        end
    end
end }

-- tab order, and which module each optional tab belongs to (hidden while that module isn't loaded)
-- sidebar groups (each is a collapsible section)
local PAGE_GROUPS = {
    { name = "Setup",          pages = { "General", "Modules", "Themes", "Profiles", "Style", "Blizzard UI" } },
    { name = "Action bars",    pages = { "Standard Bars", "Sidebars", "Controller", "Mouse", "Touchpad", "PANIC Bar", "Macros" } },
    { name = "Frames & combat", pages = { "Unit Frames", "Click Casting", "Buffs", "Nameplates", "Markers", "Helpers", "Rotation", "Damage Meter", "Combat Text", "Hazards", "Ticker" } },
    { name = "Map, info & tools", pages = { "Missions", "XP & Focus", "XP Bar", "Quests", "Quest log", "Quest callouts", "Attunements",
        "World Map", "Minimap", "Button Drawer", "Waypoint", "Bags", "Bank", "Treasurer", "Vendors", "Gold Farming",
        "Gear", "Talents", "Crafting", "Fishing", "Chat", "Chat Pane", "Friends", "Total Losers", "Super Cool", "Ugly Board", "Ugly Summons", "Ugly Eats", "Ugly Services" } },
    { name = "Look & sound",   pages = { "Graphics", "Viewport", "Fanfare", "Sound & Voice", "Games", "Pets" } },
    { name = "Uggo",           pages = { "Uggo", "Uggo FAQ", "Uggo Link" } },   -- Ugly Uggo AI: his own section, easy to find
    { name = "Help",           pages = { "Debug", "Help / FAQ", "About" } },
}
-- pages that share one entry in the sidebar, with tabs across the top: { page, tab label }. The first one is the lead
-- (its icon, and where the entry sits). Every page keeps its own name, so the search and ns.OpenConfigTab still find it.
local FAMILIES = {
    { name = "XP & Focus",      { "XP & Focus", "XP & focus" }, { "XP Bar", "XP bar" } },
    { name = "Quests",          { "Quests", "Tracker" }, { "Quest log", "Quest log" }, { "Quest callouts", "Callouts" }, { "Attunements", "Attunements" } },
    { name = "Map & arrow",     { "World Map", "World map" }, { "Minimap", "Minimap" }, { "Button Drawer", "Button drawer" }, { "Waypoint", "Arrow" } },
    { name = "Bags & bank",     { "Bags", "Bags" }, { "Bank", "Bank" } },
    { name = "Gold & auctions", { "Treasurer", "Treasurer" }, { "Vendors", "Vendors & shopping" }, { "Gold Farming", "Gold farming" } },
    { name = "Gear & talents",  { "Gear", "Gear" }, { "Talents", "Talents" } },
    { name = "Professions",     { "Crafting", "Crafting" }, { "Fishing", "Fishing" } },
    { name = "Chat & friends",  { "Chat", "Whispers" }, { "Chat Pane", "Chat pane" }, { "Friends", "Friends" }, { "Total Losers", "Losers" }, { "Super Cool", "Cool" } },
    { name = "Ugly Board",      { "Ugly Board", "The board" }, { "Ugly Summons", "Summons" }, { "Ugly Eats", "Eats" }, { "Ugly Services", "Services" } },
}
local PAGE_FAMILY = {}   -- [page name] = its family
for _, f in ipairs(FAMILIES) do
    f.lead = f[1][1]
    for _, t in ipairs(f) do PAGE_FAMILY[t[1]] = f end
end
local PAGE_ORDER, PAGE_GROUP = {}, {}
for gi, g in ipairs(PAGE_GROUPS) do
    for _, n in ipairs(g.pages) do PAGE_ORDER[#PAGE_ORDER + 1] = n PAGE_GROUP[n] = gi end
end
local PAGE_MODULE = {
    ["Unit Frames"] = "frames", ["Nameplates"] = "plates", ["Minimap"] = "minimap", ["Button Drawer"] = "drawer",
    ["Viewport"] = "viewport", ["XP Bar"] = "xpbar", ["Ticker"] = "ticker", ["Combat Text"] = "fct",
    ["Hazards"] = "hazards", ["Waypoint"] = "arrow", ["Chat"] = "chat", ["Macros"] = "macros",
    ["Helpers"] = "helpers", ["Fanfare"] = "fanfare", ["PANIC Bar"] = "panic", ["Click Casting"] = "frames", ["Crafting"] = "craft", ["Gear"] = "gear", ["Bags"] = "bags", ["Bank"] = "bags", ["Treasurer"] = "treasurer", ["Vendors"] = "treasurer",
    ["Quests"] = "quests", ["Rotation"] = "rotation", ["Games"] = "games", ["Sidebars"] = "sidebars", ["Quest callouts"] = "quests", ["Quest log"] = "quests", ["Attunements"] = "goals", ["Gold Farming"] = "gold", ["XP & Focus"] = "xpfarm", ["Missions"] = "mission", ["World Map"] = "worldmap", ["Buffs"] = "buffs", ["Chat Pane"] = "chatpane", ["Friends"] = "friends", ["Total Losers"] = "losers", ["Super Cool"] = "cool", ["Ugly Summons"] = "summons", ["Ugly Eats"] = "eats", ["Ugly Services"] = "services", ["Talents"] = "talents", ["Damage Meter"] = "meter", ["Uggo"] = "uggo", ["Uggo Link"] = "uggo", ["Fishing"] = "fish", ["Pets"] = "pets", ["Markers"] = "spot",
}
do
    local rank = {}
    for i, n in ipairs(PAGE_ORDER) do rank[n] = i end
    table.sort(PAGES, function(a, b) return (rank[a[1]] or 99) < (rank[b[1]] or 99) end)
end
-- every page shows in the list; a page whose module isn't running explains how to get it (see BuildPage)
local function PageAvailable(def) return true end
local function PageModuleMissing(def)
    local mod = PAGE_MODULE[def[1]]
    return mod and not ns.ModuleLoaded(mod) and mod or nil
end

---------------------------------------------------------------------------
-- Blizzard menus: Esc game menu button, Options > AddOns page, addon compartment
---------------------------------------------------------------------------
function UglyUI_OnAddonCompartmentClick() ns.ToggleConfig() end

-- The Esc-menu button gets dressed up so it stands out: two-tone name, the uUI crest, a border in
-- your theme color and a slow glow. All of it lives on our own overlay frame that's laid on top of
-- Blizzard's button, so nothing on the button itself is changed (it's a pooled Blizzard button).
local MENU_LABEL = "|cffff4fd8Ugly|r|cff4fe8ffUI|r"
local menuDecor
local function MenuDecor()
    if menuDecor then return menuDecor end
    local d = CreateFrame("Frame")
    d:EnableMouse(false)
    d.glow = d:CreateTexture(nil, "BACKGROUND")
    d.glow:SetTexture(ns.SOFT)
    d.glow:SetBlendMode("ADD")
    d.glow:SetPoint("TOPLEFT", -22, 14)
    d.glow:SetPoint("BOTTOMRIGHT", 22, -14)
    d.edges = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                           { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local e = d:CreateTexture(nil, "OVERLAY")
        e:SetPoint(pts[1], -1, 1)
        e:SetPoint(pts[2], 1, -1)
        if pts[3] then e:SetHeight(1) else e:SetWidth(1) end
        d.edges[i] = e
    end
    -- the two vertical edges need their own offsets so the box closes neatly
    d.edges[1]:ClearAllPoints() d.edges[1]:SetPoint("TOPLEFT", -1, 1) d.edges[1]:SetPoint("TOPRIGHT", 1, 1)
    d.edges[2]:ClearAllPoints() d.edges[2]:SetPoint("BOTTOMLEFT", -1, -1) d.edges[2]:SetPoint("BOTTOMRIGHT", 1, -1)
    d.edges[3]:ClearAllPoints() d.edges[3]:SetPoint("TOPLEFT", -1, 1) d.edges[3]:SetPoint("BOTTOMLEFT", -1, -1)
    d.edges[4]:ClearAllPoints() d.edges[4]:SetPoint("TOPRIGHT", 1, 1) d.edges[4]:SetPoint("BOTTOMRIGHT", 1, -1)
    d.icon = d:CreateTexture(nil, "OVERLAY")
    d.icon:SetTexture(ns.MEDIA .. "MinimapIcon.tga")
    d.icon:SetSize(20, 20)
    d.icon:SetPoint("LEFT", 6, 0)
    d.icon2 = d:CreateTexture(nil, "OVERLAY")
    d.icon2:SetTexture(ns.MEDIA .. "MinimapIcon.tga")
    d.icon2:SetSize(20, 20)
    d.icon2:SetPoint("RIGHT", -6, 0)
    local t = 0
    d:SetScript("OnUpdate", function(self, dt)
        t = t + dt
        local r, g, b = ns.BorderRGB()
        local a = 0.14 + 0.1 * math.sin(t * 2.5)   -- drawn on top of the button, so keep it soft
        self.glow:SetVertexColor(r, g, b, a)
        for _, e in ipairs(self.edges) do e:SetColorTexture(r, g, b, 0.95) end
    end)
    menuDecor = d
    return d
end

local function DecorateMenuButton(btn)
    local d = MenuDecor()
    if not btn then d:Hide() return end
    d:SetParent(btn)
    d:ClearAllPoints()
    d:SetAllPoints(btn)
    d:SetFrameLevel(btn:GetFrameLevel() + 2)
    d:Show()
end

function ns.AddBlizzardMenus()
    -- Esc menu
    if GameMenuFrame then
        if GameMenuFrame.AddButton and GameMenuFrame.InitButtons then
            hooksecurefunc(GameMenuFrame, "InitButtons", function(menu)
                local added = menu:AddButton(MENU_LABEL, function()
                    HideUIPanel(GameMenuFrame)
                    ns.ToggleConfig()
                end)
                -- find our (pooled) button each time the menu is built
                local found = (type(added) == "table" and added.GetText) and added or nil
                if not found and menu.buttonPool and menu.buttonPool.EnumerateActive then
                    pcall(function()
                        for b in menu.buttonPool:EnumerateActive() do
                            if b.GetText and b:GetText() == MENU_LABEL then found = b end
                        end
                    end)
                end
                pcall(DecorateMenuButton, found)
                -- move it to the top of the list: the menu stacks its buttons by layoutIndex
                if found then
                    pcall(function()
                        local lowest
                        for b in menu.buttonPool:EnumerateActive() do
                            if b ~= found and b.layoutIndex and (not lowest or b.layoutIndex < lowest) then lowest = b.layoutIndex end
                        end
                        if lowest then
                            found.layoutIndex = lowest - 1
                            if menu.MarkDirty then menu:MarkDirty() elseif menu.Layout then menu:Layout() end
                        end
                    end)
                end
            end)
        elseif GameMenuButtonAddons or GameMenuButtonMacros then
            local anchor = GameMenuButtonAddons or GameMenuButtonMacros
            local b = CreateFrame("Button", "GameMenuButtonUglyUI", GameMenuFrame, "GameMenuButtonTemplate")
            b:SetText(MENU_LABEL)
            b:SetScript("OnClick", function() HideUIPanel(GameMenuFrame) ns.ToggleConfig() end)
            pcall(DecorateMenuButton, b)
            -- older menu: put ours where the first button was, and hang that one below ours
            local first = GameMenuButtonHelp
            local moved = false
            GameMenuFrame:HookScript("OnShow", function(self)
                if not moved and first and first:GetPoint() then
                    local p1, rel, p2, x, y = first:GetPoint()
                    b:ClearAllPoints()
                    b:SetPoint(p1, rel, p2, x, y)
                    first:ClearAllPoints()
                    first:SetPoint("TOP", b, "BOTTOM", 0, -1)
                    moved = true
                elseif not first then
                    b:ClearAllPoints()
                    b:SetPoint("TOP", anchor, "BOTTOM", 0, -1)
                end
                self:SetHeight(self:GetHeight() + b:GetHeight() + 2)
            end)
        end
    end
    -- Options > AddOns page
    local panel = CreateFrame("Frame")
    panel.name = "UglyUI"
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.MEDIA .. "LogoScene.tga")
    logo:SetSize(512, 256)
    logo:SetPoint("TOPLEFT", 16, -16)
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 28)
    open:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -12)
    open:SetText("Open UglyUI settings")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        ns.ToggleConfig()
    end)
    local setup = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    setup:SetSize(220, 28)
    setup:SetPoint("LEFT", open, "RIGHT", 8, 0)
    setup:SetText("Run quick setup")
    setup:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
        ns.ShowWelcome(true)
    end)
    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -12)
    hint:SetText("Tip: type /ugly any time to open the settings.")
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(panel, "UglyUI")
        Settings.RegisterAddOnCategory(cat)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end



---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local TAB_ICONS = {
    ["Damage Meter"] = "Interface\\Icons\\Ability_DualWield",
    ["General"]     = "Interface\\Icons\\INV_Misc_Gear_01",
    ["Themes"]      = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
    ["Profiles"]    = "Interface\\Icons\\INV_Misc_Book_09",
    ["Standard Bars"] = "Interface\\Icons\\INV_Misc_Bag_08",
    ["Sidebars"]    = "Interface\\Icons\\INV_Misc_Book_11",
    ["Games"]       = "Interface\\Icons\\Spell_Fire_Volcano",
    ["Pets"]        = "Interface\\Icons\\Ability_Hunter_BeastCall",
    ["Uggo"]        = "Interface\\Icons\\INV_Gizmo_02",
    ["Uggo FAQ"]    = "Interface\\Icons\\INV_Misc_Book_09",
    ["Fishing"]     = "Interface\\Icons\\Trade_Fishing",
    ["Rotation"]    = "Interface\\Icons\\INV_Misc_Book_07",
    ["Controller"]  = "Interface\\Icons\\INV_Gizmo_01",
    ["Mouse"]       = "Interface\\Icons\\Spell_Nature_Lightning",
    ["Touchpad"]    = "Interface\\Icons\\Ability_Hunter_Pathfinding",
    ["Style"]       = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02",
    ["Unit Frames"] = "Interface\\Icons\\INV_Misc_Head_Human_01",
    ["Minimap"]     = "Interface\\Icons\\INV_Misc_Map_01",
    ["Graphics"]    = "Interface\\Icons\\INV_Misc_Spyglass_03",
    ["Viewport"]    = "Interface\\Icons\\Spell_Nature_LightningShield",
    ["Ticker"]      = "Interface\\Icons\\INV_Scroll_03",
    ["XP Bar"]      = "Interface\\Icons\\Spell_Lightning_LightningBolt01",
    ["Macros"]      = "Interface\\Icons\\INV_Misc_Book_11",
    ["Helpers"]     = "Interface\\Icons\\Spell_Nature_StoneSkinTotem",
    ["Fanfare"]     = "Interface\\Icons\\INV_Misc_Horn_01",
    ["Help / FAQ"]  = "Interface\\Icons\\INV_Misc_QuestionMark",
    ["About"]       = "Interface\\Icons\\Spell_Nature_LightningShield",
    ["Blizzard UI"] = "Interface\\Icons\\Ability_Stealth",
    ["Modules"]     = "Interface\\Icons\\INV_Misc_EngGizmos_20",
    ["Nameplates"]  = "Interface\\Icons\\Ability_Warrior_BattleShout",
    ["Button Drawer"] = "Interface\\Icons\\INV_Misc_Bag_10",
    ["Combat Text"] = "Interface\\Icons\\Ability_Warrior_Revenge",
    ["Hazards"]     = "Interface\\Icons\\Spell_Fire_Fire",
    ["Waypoint"]    = "Interface\\Icons\\INV_Misc_Spyglass_02",
    ["Chat"]        = "Interface\\Icons\\INV_Letter_15",
    ["Sound & Voice"] = "Interface\\Icons\\INV_Misc_Drum_01",
    ["PANIC Bar"]   = "Interface\\Icons\\INV_Misc_Bomb_04",
    ["Click Casting"] = "Interface\\Icons\\Spell_Nature_MagicImmunity",
    ["Crafting"]    = "Interface\\Icons\\Trade_LeatherWorking",
    ["Gear"]        = "Interface\\Icons\\INV_Chest_Chain_05",
    ["Bags"]        = "Interface\\Icons\\INV_Misc_Bag_08",
    ["Bank"]        = "Interface\\Icons\\INV_Misc_Coin_17",
    ["Vendors"]     = "Interface\\Icons\\INV_Misc_Bag_10",
    ["Treasurer"]   = "Interface\\Icons\\INV_Misc_Coin_02",
    ["Quests"]      = "Interface\\Icons\\INV_Misc_Book_08",
    ["Quest callouts"] = "Interface\\Icons\\INV_Letter_15",
    ["Quest log"]   = "Interface\\Icons\\INV_Misc_Note_02",
    ["Attunements"] = "Interface\\Icons\\INV_Misc_Book_09",
    ["Missions"]    = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
    ["XP & Focus"]  = "Interface\\Icons\\Spell_Holy_BlessingOfStrength",
    ["Gold Farming"] = "Interface\\Icons\\INV_Misc_Coin_01",
    ["World Map"]   = "Interface\\Icons\\INV_Misc_Map02",
    ["Buffs"]       = "Interface\\Icons\\Spell_Holy_WordFortitude",
    ["Chat Pane"]   = "Interface\\Icons\\INV_Letter_02",
    ["Friends"]     = "Interface\\Icons\\INV_Misc_GroupNeedMore",
    ["Total Losers"] = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    ["Super Cool"] = "Interface\\Icons\\INV_ValentinesCandy",
    ["Markers"]     = "Interface\\Icons\\Ability_Hunter_SniperShot",
    ["Debug"]       = "Interface\\Icons\\INV_Misc_Wrench_01",
    ["Talents"]     = "Interface\\Icons\\Ability_Marksmanship",
}

local function RoundIcon(parent, size, icon)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local ring = Paint(ns.MaskedTex(f, "ARTWORK", "circle"), "edge")
    ring:SetAllPoints()
    local ic = ns.MaskedTex(f, "ARTWORK", "circle", 1)
    ns.Inset(ic, f, 2)
    ic:SetTexture(icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = ic
    return f
end

local function BuildConfig()
    cfg = CreateFrame("Frame", "UglyUIConfig", UIParent)
    cfg:SetSize(710, 680)
    cfg:SetPoint("CENTER")
    cfg:SetFrameStrata("DIALOG")
    cfg:SetMovable(true)
    cfg:EnableMouse(true)
    cfg:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "UglyUIConfig")

    -- body: soft outer glow, neon edge, dark glass
    local glow = Paint(cfg:CreateTexture(nil, "BACKGROUND", nil, -8), "glow")
    glow:SetTexture(ns.SOFT)
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", -60, 60)
    glow:SetPoint("BOTTOMRIGHT", 60, -60)
    local edge = Paint(cfg:CreateTexture(nil, "BACKGROUND", nil, -6), "edge")
    edge:SetAllPoints()
    local body = cfg:CreateTexture(nil, "BACKGROUND", nil, -5)
    body:SetPoint("TOPLEFT", 2, -2)
    body:SetPoint("BOTTOMRIGHT", -2, 2)
    body:SetColorTexture(0.025, 0.025, 0.04, 0.97)

    -- header with a lightning strip along its bottom edge
    local header = CreateFrame("Frame", nil, cfg)
    header:SetPoint("TOPLEFT", 2, -2)
    header:SetPoint("TOPRIGHT", -2, -2)
    header:SetHeight(44)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() cfg:StartMoving() end)
    header:SetScript("OnDragStop", function() cfg:StopMovingOrSizing() end)
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0.06, 0.06, 0.1, 0.95)
    local hline = Paint(header:CreateTexture(nil, "BORDER"), "edge")
    hline:SetHeight(1)
    hline:SetPoint("BOTTOMLEFT")
    hline:SetPoint("BOTTOMRIGHT")
    local bolt = Paint(header:CreateTexture(nil, "ARTWORK"), "bolt")
    bolt:SetTexture(ns.MEDIA .. "BoltH2.tga")
    bolt:SetBlendMode("ADD")
    bolt:SetPoint("LEFT", header, "BOTTOMLEFT", 150, 0)
    bolt:SetPoint("RIGHT", header, "BOTTOMRIGHT", -20, 0)
    bolt:SetHeight(26)

    local logo = RoundIcon(cfg, 58, "Interface\\Icons\\Spell_Nature_LightningShield")
    logo:SetPoint("TOPLEFT", -12, 14)
    logo:SetFrameLevel(header:GetFrameLevel() + 5)
    local title = header:CreateTexture(nil, "ARTWORK", nil, 2)
    title:SetTexture(ns.MEDIA .. "LogoText.tga")
    title:SetSize(176, 44)
    title:SetPoint("LEFT", 40, 0)
    local sub = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local ver = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("RIGHT", -40, 0)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local okV, v = pcall(getMeta, ADDON, "Version")
    ver:SetText(okV and v and ("v" .. v) or "")

    local close = CreateFrame("Button", nil, header)
    close:SetSize(24, 24)
    close:SetPoint("RIGHT", -8, 0)
    Frame1px(close)
    local x = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    x:SetPoint("CENTER", 0.5, 0)
    x:SetText("X")
    local chl = close:CreateTexture(nil, "HIGHLIGHT")
    chl:SetAllPoints()
    chl:SetColorTexture(1, 0.2, 0.2, 0.3)
    close:SetScript("OnClick", function() cfg:Hide() end)
    Tip(close, "Close", "Esc also closes this window.")

    -- sidebar with icon tabs
    local side = CreateFrame("Frame", nil, cfg)
    side:SetPoint("TOPLEFT", 2, -46)
    side:SetPoint("BOTTOMLEFT", 2, 2)
    side:SetWidth(152)
    local sbg = side:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(0.045, 0.045, 0.07, 0.95)
    local sline = Paint(side:CreateTexture(nil, "BORDER"), "dim")
    sline:SetWidth(1)
    sline:SetPoint("TOPRIGHT")
    sline:SetPoint("BOTTOMRIGHT")

    local pages, tabs = {}, {}
    local openGroup = 1
    local LayoutTabs
    local function ShowPage(n)
        if not PageAvailable(PAGES[n]) then n = 1 end
        local name = PAGES[n][1]
        local fam = PAGE_FAMILY[name]
        if fam then fam.last = n end   -- the sidebar entry comes back to the tab you were on
        local g = PAGE_GROUP[PAGES[n][1]] or 1
        if g ~= openGroup then openGroup = g if LayoutTabs then LayoutTabs() end end
        for i, pg in ipairs(pages) do pg:SetShown(i == n) end
        for i, t in ipairs(tabs) do
            local on = i == n or (fam and PAGES[i][1] == fam.lead) or false
            t.sel:SetShown(on)
            t.bar:SetShown(on)
            t.label:SetTextColor(on and 1 or 0.75, on and 1 or 0.75, on and 1 or 0.78)
            t.ic:SetAlpha(on and 1 or 0.7)
        end
        for _, f in ipairs(FAMILIES) do
            if f.strip then f.strip:SetShown(f == fam) end
            for _, b in ipairs(f == fam and f.btns or {}) do
                local on = b.page == name
                b.bar:SetShown(on)
                b:GetFontString():SetTextColor(on and 1 or 0.7, on and 1 or 0.7, on and 1 or 0.75)
            end
        end
        sub:SetText("|cff888888-|r  " .. (fam and fam.name or name))
    end
    -- placeholder for a feature whose module isn't loaded: why, and how to fix it
    local function MissingPage(i, mod)
        local pg, def = pages[i], PAGES[i]
        if not pg.missing then
            local f = CreateFrame("Frame", nil, pg)
            f:SetAllPoints()
            pg.missing = f
            Heading(f, L, -6, def[1])
            f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            f.note:SetPoint("TOPLEFT", L, -30)
            f.note:SetWidth(470)
            f.note:SetJustifyH("LEFT")
            f.note:SetSpacing(4)
            f.btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            f.btn:SetSize(160, 24)
            f.btn:SetText("Turn it on")
            f.btn:SetScript("OnClick", function()
                ns.SetModule(mod, true)
                C_Timer.After(0.2, function() if cfg and cfg.ShowPageByName then cfg.ShowPageByName(def[1]) end end)
            end)
        end
        local f, m = pg.missing, ns.MODULE_BY_KEY[mod]
        local name = m and m.name or def[1]
        local folder = m and m.addon or ("UglyUI_" .. def[1])
        if m and m.optional and ns.AddonInstalled and not ns.AddonInstalled(m.addon) then
            f.note:SetText(("|cffffd200%s is a separate addon.|r\n\nInstall |cffffd200%s|r from CurseForge (it needs UglyUI), "
                .. "then restart WoW - new addon folders only show up after a full restart."):format(name, m.optional))
            f.btn:Hide()
        elseif ns.ModuleOn(mod) then
            f.note:SetText(("|cffffd200%s isn't running yet.|r\n\nIt's switched on, but WoW only finds new addon folders "
                .. "after a full restart. Exit the game completely and start it again - a /reload isn't enough.\n\n"
                .. "Still missing after that? Make sure |cffffd200%s|r is ticked in the AddOns list on the character screen."):format(name, folder))
            f.btn:Hide()
        else
            f.note:SetText(("|cffffd200%s is switched off.|r\n\n%s\n\nTurn it on here or on the Modules page."):format(name, m and m.desc or ""))
            f.btn:ClearAllPoints()
            f.btn:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -14)
            f.btn:Show()
        end
        f:Show()
    end

    local function BuildPage(i)
        local pg, def = pages[i], PAGES[i]
        if pg.built then return end
        local mod = PageModuleMissing(def)
        if mod then MissingPage(i, mod) return end
        if pg.missing then pg.missing:Hide() end
        pg.built = true
        building = i
        local ok, err = pcall(def[2], pg)
        building = nil
        if not ok then P("settings page '" .. def[1] .. "' error: " .. tostring(err)) end
    end
    for i, def in ipairs(PAGES) do
        local t = CreateFrame("Button", nil, side)
        t:SetSize(148, 21)
        t.sel = Paint(t:CreateTexture(nil, "BACKGROUND"), "sel")
        t.sel:SetAllPoints()
        t.bar = Paint(t:CreateTexture(nil, "BORDER"), "edge")
        t.bar:SetWidth(3)
        t.bar:SetPoint("TOPLEFT")
        t.bar:SetPoint("BOTTOMLEFT")
        local hl = Paint(t:CreateTexture(nil, "HIGHLIGHT"), "hl")
        hl:SetAllPoints()
        t.ic = RoundIcon(t, 18, TAB_ICONS[def[1]] or "Interface\\Icons\\INV_Misc_QuestionMark")
        t.ic:SetPoint("LEFT", 10, 0)
        t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        t.label:SetPoint("LEFT", t.ic, "RIGHT", 7, 0)
        local fam = PAGE_FAMILY[def[1]]
        t.label:SetText(fam and fam.name or def[1])
        t:SetScript("OnClick", function() ShowPage(fam and fam.last or i) end)
        tabs[i] = t

        local pg = CreateFrame("Frame", nil, cfg)
        pg:SetPoint("TOPLEFT", 166, fam and -88 or -58)   -- room for the tabs
        pg:SetPoint("BOTTOMRIGHT", -10, 10)
        pages[i] = pg
        BuildPage(i)
    end
    -- the tabs of pages that share a sidebar entry
    for _, f in ipairs(FAMILIES) do
        f.last = nil
        f.strip = CreateFrame("Frame", nil, cfg)
        f.strip:SetPoint("TOPLEFT", 166, -56)
        f.strip:SetPoint("TOPRIGHT", -10, -56)
        f.strip:SetHeight(26)
        f.strip:Hide()
        f.btns = {}
        local w = math.min(162, math.floor((520 - (#f - 1) * 4) / #f))
        for k, t in ipairs(f) do
            local b = PushButton(f.strip, L + (k - 1) * (w + 4), 0, w, t[2], function() cfg.ShowPageByName(t[1]) end)
            b.page = t[1]
            b.bar = Paint(b:CreateTexture(nil, "OVERLAY"), "edge")
            b.bar:SetHeight(2)
            b.bar:SetPoint("BOTTOMLEFT", 1, 1)
            b.bar:SetPoint("BOTTOMRIGHT", -1, 1)
            f.btns[k] = b
        end
    end
    -- group headers: click one to open that section (one open at a time keeps the list short)
    local headers = {}
    for gi, g in ipairs(PAGE_GROUPS) do
        local h = CreateFrame("Button", nil, side)
        h:SetSize(148, 20)
        local hbg2 = h:CreateTexture(nil, "BACKGROUND")
        hbg2:SetAllPoints()
        hbg2:SetColorTexture(0.08, 0.08, 0.12, 0.9)
        local hhl = Paint(h:CreateTexture(nil, "HIGHLIGHT"), "hl")
        hhl:SetAllPoints()
        h.arrow = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h.arrow:SetPoint("LEFT", 8, 0)
        h.label = Paint(h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), "text")
        h.label:SetPoint("LEFT", 22, 0)
        h.label:SetText(g.name:upper())
        h:SetScript("OnClick", function()
            openGroup = gi
            LayoutTabs()
            -- jump to the first page in the section
            for i, def in ipairs(PAGES) do
                if PAGE_GROUP[def[1]] == gi and PageAvailable(def) then ShowPage(i) break end
            end
        end)
        headers[gi] = h
    end
    -- show tabs only for loaded modules; build pages for modules switched on since
    LayoutTabs = function()
        local y = -6
        for gi, h in ipairs(headers) do
            local count = 0
            for i in ipairs(tabs) do
                if PAGE_GROUP[PAGES[i][1]] == gi and PageAvailable(PAGES[i]) then count = count + 1 end
            end
            h:SetShown(count > 0)
            if count > 0 then
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 2, y)
                h.arrow:SetText(gi == openGroup and "-" or "+")
                y = y - 22
            end
            for i, t in ipairs(tabs) do
                if PAGE_GROUP[PAGES[i][1]] == gi then
                    local avail = PageAvailable(PAGES[i])
                    if avail then BuildPage(i) end
                    local fam = PAGE_FAMILY[PAGES[i][1]]
                    local show = avail and gi == openGroup and (not fam or fam.lead == PAGES[i][1])
                    t:SetShown(show)
                    if show then
                        t:ClearAllPoints()
                        t:SetPoint("TOPLEFT", 2, y)
                        y = y - 22
                    end
                end
            end
            if gi == openGroup and count > 0 then y = y - 4 end
        end
        -- pages not in any group (shouldn't happen) go at the end
        for i, t in ipairs(tabs) do
            if not PAGE_GROUP[PAGES[i][1]] then t:Hide() end
        end
    end
    cfg.LayoutTabs = LayoutTabs
    LayoutTabs()

    -- Newest window on top: a window that opens while the settings are up (Uggo Link, Attunements, the rotation helper...)
    -- would sit under them, since most use the same or a lower layer. While the settings are open we watch for
    -- windows that appear and lift them above the settings (and put their layer back when they close).
    -- Protected (Blizzard secure) frames are left alone.
    do
        local seen, t, lifted = {}, 0, {}
        local LIFT = { BACKGROUND = true, LOW = true, MEDIUM = true, HIGH = true, DIALOG = true }
        local function Lift(f)
            if f == cfg or (f.IsForbidden and f:IsForbidden()) or (f.IsProtected and f:IsProtected()) then return end
            local st = f:GetFrameStrata()
            if not LIFT[st] or f:GetWidth() < 120 or f:GetHeight() < 80 then return end   -- only real windows, not bars and buttons
            if not f.uglyLiftHooked then
                f.uglyLiftHooked = true
                f:HookScript("OnHide", function(self)
                    if self.uglyLiftFrom and not InCombatLockdown() then self:SetFrameStrata(self.uglyLiftFrom) end
                    self.uglyLiftFrom = nil
                end)
            end
            f.uglyLiftFrom = f.uglyLiftFrom or st
            lifted[f] = true
            f:SetFrameStrata("FULLSCREEN_DIALOG")
            f:Raise()
        end
        cfg.Lift = function(f) seen[f] = true pcall(Lift, f) end
        -- (some of the game's frames won't answer addons: they count as hidden, and don't stop the others)
        local function Shown(f)
            local ok, yes = pcall(function() return not (f.IsForbidden and f:IsForbidden()) and ns.Truthy(f:IsShown()) end)
            return ok and yes or false
        end
        local function Snapshot()
            wipe(seen)
            for _, f in ipairs({ UIParent:GetChildren() }) do if Shown(f) then seen[f] = true end end
        end
        cfg:HookScript("OnShow", Snapshot)
        -- settings closed: windows that are still open go back to their own layer
        cfg:HookScript("OnHide", function()
            for f in pairs(lifted) do
                if f.uglyLiftFrom and not InCombatLockdown() then pcall(f.SetFrameStrata, f, f.uglyLiftFrom) f.uglyLiftFrom = nil end
            end
            wipe(lifted)
        end)
        cfg:HookScript("OnUpdate", function(_, el)
            t = t + el
            if t < 0.25 then return end
            t = 0
            if InCombatLockdown() then return end
            for _, f in ipairs({ UIParent:GetChildren() }) do
                local shown = Shown(f)
                if shown and not seen[f] then pcall(Lift, f) end
                seen[f] = shown or nil
            end
        end)
    end

    cfg:HookScript("OnHide", function()   -- (hook: a plain SetScript would throw away the one above)
        ns.ExitBindMode()
        -- closing settings puts the bars back to locked (leaves move mode)
        if not DB().locked then
            DB().locked = true
            DB().editModeUnlocked = nil
            ns.SafeApply()
        end
    end)
    -- search box in the header
    local search = CreateFrame("EditBox", "UglyUIConfigSearch", header)
    search:SetSize(190, 22)
    search:SetPoint("RIGHT", ver, "LEFT", -12, 0)
    search:SetAutoFocus(false)
    search:SetFontObject("GameFontHighlightSmall")
    search:SetTextInsets(22, 6, 0, 0)
    Frame1px(search)
    local mag = search:CreateTexture(nil, "OVERLAY")
    mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    mag:SetSize(14, 14)
    mag:SetPoint("LEFT", 5, -1)
    local hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 22, 0)
    hint:SetText("Search settings...")
    Tip(search, "Search settings", "Type part of a setting's name or what it does. Enter jumps to the first match.")
    local results = CreateFrame("Frame", nil, cfg)
    results:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -2)
    results:SetWidth(330)
    results:SetFrameLevel(cfg:GetFrameLevel() + 60)
    results:EnableMouse(true)
    Frame1px(results, 0.98)
    results:Hide()
    results.rows = {}
    local flash = CreateFrame("Frame", nil, cfg)
    flash:SetFrameLevel(cfg:GetFrameLevel() + 50)
    flash.t = Paint(flash:CreateTexture(nil, "OVERLAY"), "hl")
    flash.t:SetAllPoints()
    flash:Hide()
    flash:SetScript("OnUpdate", function(self, dt)
        self.left = (self.left or 0) - dt
        self:SetAlpha(math.max(0, self.left / 1.6) * (0.6 + 0.4 * math.sin(self.left * 12)))
        if self.left <= 0 then self:Hide() end
    end)
    local function Go(hit)
        results:Hide()
        search:ClearFocus()
        ShowPage(hit.page)
        -- a setting on one of a page's own tabs: open that tab too
        local up = hit.frame and hit.frame:GetParent()
        while up and up ~= cfg do
            if up.selectTab then up.selectTab() end
            up = up:GetParent()
        end
        if hit.frame then
            flash:ClearAllPoints()
            flash:SetPoint("TOPLEFT", hit.frame, "TOPLEFT", -4, 4)
            flash:SetPoint("BOTTOMRIGHT", hit.frame, "BOTTOMRIGHT", 4, -4)
            if hit.frame.GetWidth and hit.frame:GetWidth() < 40 then flash:SetPoint("RIGHT", hit.frame, "RIGHT", 200, 0) end
            flash.left = 1.6
            flash:Show()
        end
    end
    local function Find(q)
        local words = {}
        for w in q:lower():gmatch("%S+") do words[#words + 1] = w end
        local hits, seen = {}, {}
        if #words == 0 then return hits end
        for _, e in ipairs(searchIndex) do
            local pageName = PAGES[e.page] and PAGES[e.page][1] or ""
            local fam = PAGE_FAMILY[pageName]
            if fam and not pageName:lower():find(fam.name:lower(), 1, true) then pageName = fam.name .. " > " .. pageName end
            if PageAvailable(PAGES[e.page]) then
                local hay = (e.label .. " " .. pageName .. " " .. e.text):lower()
                local ok = true
                for _, w in ipairs(words) do if not hay:find(w, 1, true) then ok = false break end end
                local key = e.page .. "|" .. e.label
                if ok and not seen[key] then
                    seen[key] = true
                    local lab = e.label:lower()
                    local score = (lab:find(words[1], 1, true) == 1 and 0) or (lab:find(words[1], 1, true) and 1)
                        or (pageName:lower():find(words[1], 1, true) and 2) or 3
                    hits[#hits + 1] = { page = e.page, label = e.label, pageName = pageName, frame = e.frame, score = score }
                end
            end
        end
        -- page names themselves
        for i, def in ipairs(PAGES) do
            if PageAvailable(def) and def[1]:lower():find(words[1], 1, true) and not seen[i .. "|" .. def[1]] then
                hits[#hits + 1] = { page = i, label = def[1], pageName = "page", score = -1 }
            end
        end
        table.sort(hits, function(a, b) if a.score ~= b.score then return a.score < b.score end return a.label < b.label end)
        return hits
    end
    local function ShowResults()
        local q = search:GetText() or ""
        hint:SetShown(q == "" and not search:HasFocus())
        local hits = Find(q)
        results.hits = hits
        if q == "" then results:Hide() return end
        local n = math.min(#hits, 14)
        for i = 1, math.max(n, 1) do
            local r = results.rows[i]
            if not r then
                r = CreateFrame("Button", nil, results)
                r:SetHeight(20)
                r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 20)
                r:SetPoint("RIGHT", -3, 0)
                local h = Paint(r:CreateTexture(nil, "HIGHLIGHT"), "hl")
                h:SetAllPoints()
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.text:SetPoint("LEFT", 6, 0)
                r.text:SetPoint("RIGHT", -6, 0)
                r.text:SetJustifyH("LEFT")
                r.text:SetWordWrap(false)
                results.rows[i] = r
            end
            local hit = hits[i]
            if hit then
                r.text:SetText(hit.label .. "   |cff888888" .. hit.pageName .. "|r")
                r:SetScript("OnClick", function() Go(hit) end)
            else
                r.text:SetText("|cff888888No settings match.|r")
                r:SetScript("OnClick", nil)
            end
            r:Show()
        end
        for i = math.max(n, 1) + 1, #results.rows do results.rows[i]:Hide() end
        results:SetHeight(math.max(n, 1) * 20 + 6)
        results:Show()
        Repaint()
    end
    search:SetScript("OnTextChanged", ShowResults)
    search:SetScript("OnEditFocusGained", function() hint:Hide() ShowResults() end)
    search:SetScript("OnEditFocusLost", function()
        hint:SetShown((search:GetText() or "") == "")
        C_Timer.After(0.2, function() if not search:HasFocus() then results:Hide() end end)
    end)
    search:SetScript("OnEnterPressed", function() local h = results.hits and results.hits[1] if h then Go(h) end end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() results:Hide() end)
    cfg.search = search

    cfg.ShowPageByName = function(name)
        for i, def in ipairs(PAGES) do if def[1] == name then ShowPage(i) end end
    end
    ShowPage(1)
    Repaint()
    cfg:Hide()
end

StaticPopupDialogs["PADSTYLEBARS_DELETE_PROFILE"] = {
    text = "Delete the UglyUI profile '%s'?",
    button1 = YES, button2 = NO,
    OnAccept = function(_, name) ns.DeleteProfile(name) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["UGLYUI_RELOAD_SETTINGS"] = {
    text = "%s\n\nReload now to switch?",
    button1 = RELOADUI or "Reload", button2 = LATER or "Later",
    OnAccept = function() ReloadUI() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["UGLYUI_FORGET_CHAR"] = {
    text = "Forget this character's own UglyUI settings and go back to the shared ones? (Reloads.)",
    button1 = YES, button2 = NO,
    OnAccept = function() ns.ForgetCharSettings() ReloadUI() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["PADSTYLEBARS_RESET"] = {
    text = "Reset all UglyUI settings? (Your spells on the bars are not touched.)",
    button1 = YES, button2 = NO,
    OnAccept = function() ns.ResetAll() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function ns.RefreshConfig()
    if not cfg then return end
    cfg.bindActive = bindMode
    Repaint()
    for _, w in ipairs(widgets) do
        local ok, err = pcall(w.Refresh, w)
        if not ok then P("settings refresh error: " .. tostring(err)) break end
    end
end

function ns.RefreshConfigTabs()
    if cfg and cfg.LayoutTabs then cfg.LayoutTabs() ns.RefreshConfig() end
end

-- put a window in front of the settings right away (does nothing when they're closed)
function ns.ToFront(f)
    if cfg and cfg:IsShown() and cfg.Lift and not InCombatLockdown() then cfg.Lift(f) end
end
-- is this window open but sitting behind the settings?
function ns.BehindConfig(f)
    return cfg and cfg:IsShown() and f:IsShown() and f:GetFrameStrata() ~= "FULLSCREEN_DIALOG" or false
end

function ns.OpenConfigTab(name)
    if not cfg then BuildConfig() end
    cfg:Show()
    cfg.ShowPageByName(name)
    ns.RefreshConfig()
end

function ns.ToggleConfig()
    if not cfg then BuildConfig() end
    if cfg:IsShown() then cfg:Hide() else cfg:Show() ns.RefreshConfig() end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
local mmb

local function PlaceMinimapButton()
    local a = math.rad(DB().minimap.angle or 215)
    local r = (Minimap:GetWidth() / 2) + 8
    mmb:ClearAllPoints()
    mmb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function ns.UpdateMinimapButton()
    if not mmb then return end
    mmb:SetShown(not DB().minimap.hide)
    PlaceMinimapButton()
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.CreateMinimapButton()
    if mmb or not Minimap then return end
    mmb = CreateFrame("Button", "UglyUIMinimapButton", Minimap)
    mmb:SetSize(32, 32)
    mmb:SetFrameStrata("MEDIUM")
    mmb:SetFrameLevel(8)
    mmb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mmb:RegisterForDrag("LeftButton")
    ns.minimapButton = mmb

    -- custom uUI crest (no Blizzard tracking ring)
    local glow = mmb:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(ns.SOFT)
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize(48, 48)
    glow:SetVertexColor(0.7, 0.3, 1, 0)
    local icon = mmb:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.MEDIA .. "MinimapIcon.tga")
    icon:SetAllPoints()
    mmb.icon = icon
    mmb:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 1, -1) icon:SetPoint("BOTTOMRIGHT", 1, -1) end)
    mmb:SetScript("OnMouseUp", function() icon:SetAllPoints() end)
    mmb:HookScript("OnEnter", function() glow:SetVertexColor(0.7, 0.3, 1, 0.6) end)
    mmb:HookScript("OnLeave", function() glow:SetVertexColor(0.7, 0.3, 1, 0) end)

    mmb:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            DB().locked = not DB().locked
            P(DB().locked and "bars locked." or "bars unlocked - drag to move.")
            ns.SafeApply()
        else
            ns.ToggleConfig()
        end
    end)
    mmb:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            DB().minimap.angle = math.deg(math.atan2(py / s - my, px / s - mx))
            PlaceMinimapButton()
        end)
    end)
    mmb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mmb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("UglyUI")
        GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
        GameTooltip:AddLine("Right-click: lock / unlock bars", 1, 1, 1)
        GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
        if ns.OpenDrawer and DB().drawer and DB().drawer.enabled then
            GameTooltip:AddLine(("Your other minimap buttons (%d) are in the drawer."):format(ns.DrawerCount and ns.DrawerCount() or 0), 0.7, 0.7, 1)
            ns.OpenDrawer(self)
        end
        GameTooltip:Show()
    end)
    mmb:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ns.UpdateMinimapButton()
end
