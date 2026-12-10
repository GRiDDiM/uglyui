-- UglyUI - Ugly 1337 text
-- Turns what you type into cooler-looking text: classic 1337 (h3ll0), fancy lookalike letters
-- (ĥèlłø-style, using only letters WoW's chat font can draw so nobody sees boxes), or a mix.
--
--   * /leet (or /1337) opens a small window: type, pick a style, then Ctrl+C the result or press
--     "Put in chat" to drop it into your chat box.
--   * /leet some text   opens the window with that text already translated.
--   * /leet copy   puts the last message you sent in the box, selected, so Ctrl+C copies it.
--   * Auto mode (/leet auto, or the tick box in the window): everything you send in chat and in
--     whisper windows gets translated as you press Enter. Slash commands, item/spell links, raid
--     marks like {star} and smileys like :) are never touched.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "leet",
    defaults = {
        style = "fancy",   -- "1337", "fancy" or "mixed"
        auto  = false,     -- translate what you send in chat
        point = false,     -- where you dragged the window to (false = next to the settings, or the middle)
    },
}
ns.RegisterModule(M)

local STYLES = { "1337", "fancy", "mixed" }
local STYLE_NAME = { ["1337"] = "1337 (h3ll0)", fancy = "Fancy (Hëllø)", mixed = "Mixed (H3llø)" }
local MAX_BYTES = 255   -- WoW's chat message limit; fancy letters take 2-3 bytes each

-- classic leet: plain ASCII, same length as what you typed
local LEET = { a = "4", e = "3", i = "1", o = "0", s = "5", t = "7", g = "9", b = "8", z = "2" }

-- lookalike letters. Only Latin-1 / Windows-1252 characters: WoW's chat fonts have these, so other
-- players see them properly (fancier Unicode symbols show up as empty boxes in game).
-- Each letter cycles through its options by position, so the same text always looks the same.
local FANCY = {
    A = { "Ä", "Å", "À", "Â" },  a = { "ä", "å", "à", "â" },
    B = { "ß" },                 b = { "þ" },
    C = { "Ç", "©" },            c = { "ç", "¢" },
    D = { "Ð" },                 d = { "ð" },
    E = { "Ë", "€", "É", "Ê" },  e = { "ë", "é", "ê", "è" },
    F = { "ƒ" },                 f = { "ƒ" },
    I = { "Ï", "Î", "Ì" },       i = { "ï", "î", "ì", "¡" },
    N = { "Ñ" },                 n = { "ñ" },
    O = { "Ø", "Ö", "Ô", "Õ" },  o = { "ø", "ö", "ô", "õ" },
    P = { "Þ", "¶" },            p = { "þ" },
    R = { "®" },
    S = { "Š", "§", "$" },       s = { "š", "§" },
    T = { "†" },                 t = { "†" },
    U = { "Ü", "Û", "Ù" },       u = { "ü", "µ", "û", "ù" },
    X = { "×" },                 x = { "×" },
    Y = { "¥", "Ÿ", "Ý" },       y = { "ÿ", "ý", "¥" },
    Z = { "Ž" },                 z = { "ž" },
}

local function Letter(ch, n, style)
    if style == "1337" then
        return LEET[ch:lower()] or ch
    elseif style == "mixed" then
        -- vowels and s/t as numbers, everything else fancy
        local l = LEET[ch:lower()]
        if l and ch:lower():find("[aeiost]") then return l end
    end
    local opts = FANCY[ch]
    return opts and opts[(n - 1) % #opts + 1] or ch
end

-- smiley codes the whisper windows turn into pictures (set by Messenger.lua); left alone
local function IsSmiley(tok) return ns.ChatEmojiCodes and ns.ChatEmojiCodes[tok] end

-- translate one plain-text stretch. st.n counts letters (picks each letter's variant), st.room is how
-- many extra bytes the fancy letters may still add before the message would pass WoW's 255-byte limit.
local function Plain(text, style, st)
    local out = {}
    for tok, space in text:gmatch("(%S*)(%s*)") do
        if tok ~= "" then
            if IsSmiley(tok) or tok:find("^https?://") or tok:find("^www%.") then
                out[#out + 1] = tok
            else
                -- one UTF-8 character at a time (accents you typed yourself pass through)
                for ch in tok:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                    local new = ch
                    if #ch == 1 and ch:find("%a") then
                        st.n = st.n + 1
                        new = Letter(ch, st.n, style)
                        -- no room left for a 2-3 byte letter: keep the plain one
                        if #new - #ch > st.room then new = ch end
                        st.room = st.room - (#new - #ch)
                    end
                    out[#out + 1] = new
                end
            end
        end
        if space ~= "" then out[#out + 1] = space end
    end
    return table.concat(out)
end

-- Translate a whole message. Links (|H..|h..|h), colors (|c..|r), textures (|T..|t), raid marks ({star})
-- and smileys come through exactly as they were.
function ns.Leetify(text, style)
    if type(text) ~= "string" or text == "" then return text end
    style = style or (db and db.leet and db.leet.style) or "fancy"
    -- walk the text: protected bits are copied as they are, everything between them gets translated
    local PROTECT = { "|H.-|h.-|h", "|T.-|t", "|c%x%x%x%x%x%x%x%x", "|r", "{%a+%d?}" }
    local st = { n = 0, room = math.max(0, MAX_BYTES - #text) }
    local parts, pos = {}, 1
    while pos <= #text do
        local s, e
        for _, p in ipairs(PROTECT) do
            local ps, pe = text:find(p, pos)
            if ps and (not s or ps < s) then s, e = ps, pe end
        end
        local chunk = text:sub(pos, (s or #text + 1) - 1)
        if chunk ~= "" then parts[#parts + 1] = Plain(chunk, style, st) end
        if not s then break end
        parts[#parts + 1] = text:sub(s, e)
        pos = e + 1
    end
    return table.concat(parts)
end

---------------------------------------------------------------------------
-- Auto mode: translate what you send
---------------------------------------------------------------------------
local lastSent   -- the last message you sent (as it went out), for /leet copy

-- for the whisper windows (Messenger.lua sends those itself)
function ns.LeetOutgoing(text)
    if type(text) ~= "string" or text:find("^%s*/") then return text end
    if db and db.leet.auto then text = ns.Leetify(text) end
    lastSent = text
    return text
end

-- Blizzard's chat box: ParseText(editBox, send) runs right before the message goes out, after slash
-- commands have already been handled - so anything still starting with "/" is left alone. Depending on
-- the game version it's the global ChatEdit_ParseText or a method on each chat box, and "send" is 1 or
-- true (0 / nil / false while you're still typing), so we hook whatever exists and accept both.
local hookInfo = { global = false, boxes = 0, fired = 0, changed = 0 }
local function OnParse(editBox, send)
    hookInfo.fired = hookInfo.fired + 1
    if not send or send == 0 or type(editBox) ~= "table" or not editBox.GetText then return end
    local text = editBox:GetText()
    if type(text) ~= "string" or text == "" or text:find("^%s*/") then return end
    if db and db.leet.auto then
        local new = ns.Leetify(text)
        if new ~= text then
            editBox:SetText(new)
            hookInfo.changed = hookInfo.changed + 1
            text = new
        end
    end
    lastSent = text
end
if type(ChatEdit_ParseText) == "function" then
    hooksecurefunc("ChatEdit_ParseText", OnParse)
    hookInfo.global = true
end
local function HookBoxes()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and not eb.uglyLeet and type(eb.ParseText) == "function" and eb.ParseText ~= ChatEdit_ParseText then
            eb.uglyLeet = true
            hooksecurefunc(eb, "ParseText", function(self, send) OnParse(self, send) end)
            hookInfo.boxes = hookInfo.boxes + 1
        end
    end
end
HookBoxes()
local chatHooked = hookInfo.global or hookInfo.boxes > 0

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local W = CreateFrame("Frame", "UglyUILeetFrame", UIParent)
W:SetSize(380, 196)
W:SetPoint("CENTER", 0, 120)
W:SetFrameStrata("DIALOG")
W:SetClampedToScreen(true)
W:SetMovable(true)
W:EnableMouse(true)
W:RegisterForDrag("LeftButton")
W:SetScript("OnDragStart", W.StartMoving)
W:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    -- remember where you put it
    local p, _, rp, x, y = self:GetPoint(1)
    if db and p then db.leet.point = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) } end
end)
W:Hide()
tinsert(UISpecialFrames, "UglyUILeetFrame")
W.edge = W:CreateTexture(nil, "BACKGROUND", nil, -2)
W.edge:SetAllPoints()
W.bg = W:CreateTexture(nil, "BACKGROUND", nil, -1)
W.bg:SetPoint("TOPLEFT", 2, -2)
W.bg:SetPoint("BOTTOMRIGHT", -2, 2)
W.bg:SetColorTexture(0.03, 0.03, 0.05, 0.95)
W.title = W:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
W.title:SetPoint("TOPLEFT", 12, -10)
W.title:SetText("Ugly 1337 text")

local function Btn(w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, W)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.t:SetPoint("CENTER")
    b.t:SetText(text)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnClick", onClick)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local function Box(y, label)
    local l = W:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetPoint("TOPLEFT", 12, y)
    l:SetText(label)
    local e = CreateFrame("EditBox", nil, W)
    e:SetPoint("TOPLEFT", 12, y - 14)
    e:SetPoint("RIGHT", W, "RIGHT", -12, 0)
    e:SetHeight(26)
    e:SetAutoFocus(false)
    e:SetFontObject("ChatFontNormal")
    e:SetTextInsets(6, 6, 0, 0)
    e:SetMaxBytes(MAX_BYTES + 1)
    e.bg = e:CreateTexture(nil, "BACKGROUND")
    e.bg:SetAllPoints()
    e.bg:SetColorTexture(0, 0, 0, 0.6)
    e:SetScript("OnEscapePressed", function() W:Hide() end)
    return e
end

local close = Btn(22, 22, "X", function() W:Hide() end)
close:SetPoint("TOPRIGHT", -6, -6)

local input = Box(-38, "Type here")
local output = Box(-84, "Cool version  |cffaaaaaa(Ctrl+A, then Ctrl+C to copy)|r")

local function Update()
    local out = ns.Leetify(input:GetText() or "")
    output.value = out
    output:SetText(out)
end
input:SetScript("OnTextChanged", Update)
input:SetScript("OnEnterPressed", function()
    output:SetFocus()
    output:HighlightText()
end)
-- the result box is for copying: if it gets edited, put the translation back
output:SetScript("OnTextChanged", function(self, user)
    if user and self.value and self:GetText() ~= self.value then self:SetText(self.value) self:HighlightText() end
end)
output:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)

local styleBtn = Btn(130, 22, "", nil, "Click to switch style.")
styleBtn:SetPoint("TOPLEFT", 12, -134)
local function StyleText() styleBtn.t:SetText("Style: " .. (STYLE_NAME[db.leet.style] or db.leet.style)) end
styleBtn:SetScript("OnClick", function()
    local i = 1
    for k, s in ipairs(STYLES) do if s == db.leet.style then i = k end end
    db.leet.style = STYLES[i % #STYLES + 1]
    StyleText()
    Update()
    if ns.RefreshConfig then ns.RefreshConfig() end   -- the Chat tab shows the same setting
end)

local toChat = Btn(110, 22, "Put in chat", function()
    local text = output.value
    if not text or text == "" then return end
    if ChatFrame_OpenChat then ChatFrame_OpenChat(text, DEFAULT_CHAT_FRAME) end
end, "Opens your chat box with the cool text in it - press Enter there to send it.")
toChat:SetPoint("LEFT", styleBtn, "RIGHT", 8, 0)

local copy = Btn(90, 22, "Select all", function()
    output:SetFocus()
    output:HighlightText()
end, "Selects the result so Ctrl+C copies it. (WoW doesn't let addons copy for you.)")
copy:SetPoint("LEFT", toChat, "RIGHT", 8, 0)

local auto = CreateFrame("CheckButton", nil, W, "UICheckButtonTemplate")
auto:SetSize(22, 22)
auto:SetPoint("TOPLEFT", 10, -162)
auto.label = auto:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
auto.label:SetPoint("LEFT", auto, "RIGHT", 2, 0)
auto.label:SetText("Auto: translate everything I send in chat and whispers")
auto:SetScript("OnClick", function(self)
    db.leet.auto = self:GetChecked() and true or false
    ns.P(("1337 auto mode %s."):format(db.leet.auto and "|cff33ff33on|r" or "off"))
    if db.leet.auto then ns.LeetCheckHook() end
    if ns.RefreshConfig then ns.RefreshConfig() end
end)
auto:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Auto 1337", 1, 0.82, 0)
    GameTooltip:AddLine("Every message you send is translated as you press Enter. Slash commands, links, raid marks "
        .. "and smileys are left alone. Turn it off here or with /leet auto.", 1, 1, 1, true)
    GameTooltip:Show()
end)
auto:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function Style()
    local r, g, b = ns.BorderRGB()
    W.edge:SetColorTexture(r, g, b, 0.95)
    for _, btn in ipairs({ close, styleBtn, toChat, copy }) do btn.bg:SetColorTexture(r * 0.3, g * 0.3, b * 0.3, 1) end
end

-- where it opens: where you last dragged it; else beside the settings window (never on top of it); else the middle
local function Place()
    W:ClearAllPoints()
    local pt = db.leet.point
    if type(pt) == "table" and pt[1] then
        W:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])
        return
    end
    local cfg = _G.UglyUIConfig
    if cfg and cfg:IsShown() then
        local right = (cfg:GetRight() or 0) * cfg:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local roomRight = UIParent:GetWidth() - right
        if roomRight >= W:GetWidth() + 8 then
            W:SetPoint("TOPLEFT", cfg, "TOPRIGHT", 8, 0)
        else
            W:SetPoint("TOPRIGHT", cfg, "TOPLEFT", -8, 0)
        end
        return
    end
    W:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
end

function ns.ShowLeet(text)
    db = ns.GetDB()
    if not W:IsShown() then Place() end
    Style()
    StyleText()
    auto:SetChecked(db.leet.auto)
    W:Show()
    if text and text ~= "" then
        input:SetText(text)
        output:SetFocus()
        output:HighlightText()
    else
        input:SetFocus()
    end
    Update()
end

-- /leet copy: your last sent message, selected and ready for Ctrl+C (addons can't write to the clipboard)
function ns.ShowLeetCopy()
    if not lastSent then ns.P("nothing to copy yet - send a message first, then /leet copy.") return end
    ns.ShowLeet()
    input:SetText("")                 -- clears the result too
    output.value = lastSent
    output:SetText(lastSent)
    output:SetFocus()
    output:HighlightText()
    ns.P("your last message is selected in the 1337 box - press Ctrl+C to copy it.")
end

SLASH_UGLYUILEET1, SLASH_UGLYUILEET2 = "/leet", "/1337"
SlashCmdList.UGLYUILEET = function(msg)
    db = ns.GetDB()
    msg = msg or ""
    if msg:lower():match("^%s*auto%s*$") then
        db.leet.auto = not db.leet.auto
        auto:SetChecked(db.leet.auto)
        ns.P(("1337 auto mode %s. Everything you send in chat %s."):format(
            db.leet.auto and "|cff33ff33on|r" or "off", db.leet.auto and "gets translated" or "goes out as you typed it"))
        if db.leet.auto then ns.LeetCheckHook() end
        if ns.RefreshConfig then ns.RefreshConfig() end
        return
    end
    if msg:lower():match("^%s*copy%s*$") then ns.ShowLeetCopy() return end
    if msg:lower():match("^%s*test%s*$") then
        HookBoxes()
        ns.P(("1337 check: auto %s, global hook %s, chat box hooks %d, ran %d times, changed %d messages. "
            .. "ChatEdit_ParseText=%s, ChatEdit_SendText=%s, box ParseText=%s, box SendText=%s"):format(
            db.leet.auto and "on" or "off", hookInfo.global and "yes" or "no", hookInfo.boxes, hookInfo.fired, hookInfo.changed,
            type(ChatEdit_ParseText), type(ChatEdit_SendText),
            type(ChatFrame1EditBox and ChatFrame1EditBox.ParseText), type(ChatFrame1EditBox and ChatFrame1EditBox.SendText)))
        return
    end
    local style = msg:lower():match("^%s*style%s+(%S+)")
    if style then
        for _, s in ipairs(STYLES) do if s == style then db.leet.style = s end end
        ns.P("1337 style: " .. (STYLE_NAME[db.leet.style] or db.leet.style) .. ".")
        if W:IsShown() then StyleText() Update() end
        if ns.RefreshConfig then ns.RefreshConfig() end
        return
    end
    ns.ShowLeet(msg:match("^%s*(.-)%s*$"))
end

-- this client's chat box may not have the function we hook: say so instead of silently doing nothing
local warned = false
function ns.LeetCheckHook()
    HookBoxes()
    chatHooked = hookInfo.global or hookInfo.boxes > 0
    if chatHooked or warned then return end
    warned = true
    ns.P("1337 auto mode works in UglyUI whisper windows, but this game version's main chat box can't be "
        .. "changed by addons - use /leet to translate and paste there.")
    if ns.DebugNote then ns.DebugNote("1337: ChatEdit_ParseText missing, main chat auto mode unavailable") end
end

function M.init() db = ns.GetDB() end
function M.apply()
    db = ns.GetDB()
    if W:IsShown() then
        Style()
        StyleText()
        auto:SetChecked(db.leet.auto)
        Update()
    end
end
