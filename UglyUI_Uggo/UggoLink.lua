-- UglyUI - Uggo Link: let Uggo talk to an outside AI (or anything else) through a companion addon.
--
-- WoW addons can't go online, so Uggo never connects to anything himself. Instead a small companion
-- addon (yours, not part of UglyUI) hands him a "provider": messages that something outside WoW wrote
-- into a Lua file, and a way to queue replies in SavedVariables for that outside thing to pick up.
-- Without a provider this file does nothing and shows nothing.
--
-- Protocol v1 (full guide: UGGO_LINK.md in this folder, and /ugly > Uggo Link):
--   UGGO_LINK_PROVIDERS = UGGO_LINK_PROVIDERS or {}
--   table.insert(UGGO_LINK_PROVIDERS, {
--       id = "myai", name = "My AI",                       -- shown on the window
--       messages = function() return { { id=1, from="bot", name="Bot", text="hi", time="3:04pm", mine=false, toUggo=false, tag="DM" }, ... } end,
--       targets  = function() return { { key="room", label="Everyone" }, ... } end,   -- optional; default one target
--       send     = function(targetKey, text) ... return true end,                      -- queue it in your SavedVariables
--       status   = function() return "last sync 3:04pm" end,                          -- optional
--       missed   = function(question) ... return true end,   -- optional: Uggo couldn't answer; return true if you'll ask your AI
--       taught   = function(question, answer) end,           -- optional: the player taught Uggo this (/uggo teach)
--       sync     = function() ReloadUI() end,                -- optional: what the SYNC button does (default /reload)
--       unread   = function() return 3, true end,            -- optional: new messages, and whether one is for Uggo
--       seen     = function() end,                           -- optional: called when the window is opened
--   })
-- /uggo link opens the window.

local ns = UglyUI
if not ns then return end

local L = {}
ns.UggoLink = L
UGGO_LINK_PROVIDERS = UGGO_LINK_PROVIDERS or {}
L.VERSION = 1

local current = 1
local frame, log, edit, toBtn, status, title, pickBtn
local targetIndex = 1

local function Providers()
    local out = {}
    for _, p in ipairs(UGGO_LINK_PROVIDERS) do
        if type(p) == "table" and type(p.messages) == "function" and type(p.send) == "function" then out[#out + 1] = p end
    end
    return out
end
function L.HasProvider() return #Providers() > 0 end
function L.Register(p) table.insert(UGGO_LINK_PROVIDERS, p) end

local function P() local list = Providers() if current > #list then current = 1 end return list[current] end
local function Call(p, fn, ...) if p and type(p[fn]) == "function" then local ok, a, b = pcall(p[fn], ...) if ok then return a, b end end end
local function Targets(p) local t = Call(p, "targets") if type(t) ~= "table" or #t == 0 then t = { { key = "default", label = p and p.name or "AI" } } end return t end
local function Clean(s) return (tostring(s or ""):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Uggo calls this when he can't answer a question; the first provider that takes it gets named in his reply.
ns.UggoMissed = function(q)
    for _, p in ipairs(Providers()) do
        if Call(p, "missed", Clean(q):sub(1, 200)) then return p.name or "my AI friend" end
    end
end

-- The player taught Uggo an answer (/uggo teach): tell every provider that wants to know, so their AI can learn it too.
ns.UggoTaught = function(q, a)
    for _, p in ipairs(Providers()) do Call(p, "taught", Clean(q):sub(1, 120), Clean(a):sub(1, 250)) end
end

local function Render()
    if not log then return end
    local p = P()
    log:Clear()
    if not p then log:AddMessage("|cff888888No Uggo Link companion installed. See /ugly > Uggo Link.|r") return end
    title:SetText(("|cff39d4ff%s|r  |cffb36bffvia Uggo|r"):format((p.name or "UGGO LINK"):upper()))
    local msgs = Call(p, "messages") or {}
    if #msgs == 0 then log:AddMessage("|cff888888Nothing yet. Messages show up here after your companion syncs and you /reload.|r") end
    for _, m in ipairs(msgs) do
        local who = m.mine and "|cff54ffc8YOU|r" or ("|cff39d4ff%s|r"):format(m.name or m.from or "?")
        local tag = m.tag and ("|cff7fe9ff(%s)|r "):format(m.tag) or ""
        local col = m.pending and "aaaaaa" or (m.toUggo and "d9b8ff" or "ffffff")
        log:AddMessage(("|cff777777%s|r %s%s: |cff%s%s|r"):format(m.time or "", tag, who, col, m.text or ""))
    end
    log:ScrollToBottom()
    status:SetText(Call(p, "status") or "")
    local t = Targets(p)
    if targetIndex > #t then targetIndex = 1 end
    toBtn:SetText("To: " .. (t[targetIndex].label or t[targetIndex].key))
    pickBtn:SetShown(#Providers() > 1)
end

local function Build()
    if frame then return end
    local ok
    ok, frame = pcall(CreateFrame, "Frame", "UglyUIUggoLink", UIParent, "BackdropTemplate")
    if not ok or not frame then frame = CreateFrame("Frame", "UglyUIUggoLink", UIParent) end
    frame:SetSize(520, 360); frame:SetPoint("CENTER"); frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton"); frame:SetClampedToScreen(true)
    frame:SetScript("OnDragStart", frame.StartMoving); frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        frame:SetBackdropColor(0.01, 0.04, 0.07, 0.94); frame:SetBackdropBorderColor(0.7, 0.42, 1, 0.8)
    end
    tinsert(UISpecialFrames, "UglyUIUggoLink")
    local face = frame:CreateTexture(nil, "ARTWORK"); face:SetSize(34, 34); face:SetPoint("TOPLEFT", 8, -6)
    face:SetTexture("Interface\\AddOns\\UglyUI_Uggo\\media\\Uggo")
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", face, "TOPRIGHT", 8, -2)
    status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); status:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
    pickBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"); pickBtn:SetSize(80, 20); pickBtn:SetPoint("TOPRIGHT", -30, -10); pickBtn:SetText("Switch")
    pickBtn:SetScript("OnClick", function() current = current % #Providers() + 1 targetIndex = 1 Render() end)

    log = CreateFrame("ScrollingMessageFrame", nil, frame)
    log:SetPoint("TOPLEFT", 10, -48); log:SetPoint("BOTTOMRIGHT", -10, 40)
    log:SetFontObject(GameFontHighlightSmall); log:SetJustifyH("LEFT"); log:SetFading(false); log:SetMaxLines(500)
    if log.SetIndentedWordWrap then log:SetIndentedWordWrap(true) end
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, d) for _ = 1, 2 do if d > 0 then self:ScrollUp() else self:ScrollDown() end end end)

    toBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"); toBtn:SetSize(140, 22); toBtn:SetPoint("BOTTOMLEFT", 8, 9)
    toBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    toBtn:SetScript("OnClick", function(_, b)
        local t = Targets(P())
        targetIndex = (b == "RightButton") and (targetIndex - 2) % #t + 1 or targetIndex % #t + 1
        Render()
    end)
    local sync = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"); sync:SetSize(70, 22); sync:SetPoint("BOTTOMRIGHT", -8, 9); sync:SetText("SYNC")
    sync:SetScript("OnClick", function() local p = P() if p and type(p.sync) == "function" then pcall(p.sync) else ReloadUI() end end)
    sync:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP") GameTooltip:SetText("Save + reload")
        GameTooltip:AddLine("WoW only saves what you typed on /reload or logout. Your companion's sync then sends it and brings back new messages.", 1, 1, 1, true) GameTooltip:Show() end)
    sync:SetScript("OnLeave", GameTooltip_Hide)
    edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate"); edit:SetAutoFocus(false); edit:SetMaxLetters(500); edit:SetHeight(22)
    edit:SetPoint("LEFT", toBtn, "RIGHT", 10, 0); edit:SetPoint("RIGHT", sync, "LEFT", -8, 0)
    edit:SetScript("OnEnterPressed", function(self)
        local text, p = Clean(self:GetText()), P()
        if text ~= "" and p then
            local t = Targets(p)[targetIndex]
            if Call(p, "send", t.key, text) then ns.P(("Queued for %s - it goes out after /reload (or logout) and your companion's next sync."):format(t.label or t.key)) end
        end
        self:SetText(""); self:ClearFocus(); Render()
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame:Hide()
end

function L.Show(providerId)
    if not L.HasProvider() then ns.P("Uggo Link: no companion addon installed. /ugly > Uggo Link explains how to connect your own AI.") return end
    if providerId then for i, p in ipairs(Providers()) do if p.id == providerId then current = i end end end
    Build(); Render(); frame:Show()
    Call(P(), "seen")
end
function L.Toggle(providerId) if frame and frame:IsShown() then frame:Hide() else L.Show(providerId) end end

-- tell the player about new mail a few seconds after login
-- (Uggo loads on demand, often after login, so don't wait for PLAYER_LOGIN if it already happened)
local function Announce()
    C_Timer.After(10, function()
        for _, p in ipairs(Providers()) do
            local n, forUggo = Call(p, "unread")
            if type(n) == "number" and n > 0 and ns.UggoSay then
                ns.UggoSay(("Beep! %d new message%s from %s%s. Type /uggo link to read them."):format(n, n == 1 and "" or "s", p.name or "your AI", forUggo and " - one's for me" or ""))
                return
            end
        end
    end)
end
if IsLoggedIn() then Announce() else
    local ev = CreateFrame("Frame"); ev:RegisterEvent("PLAYER_LOGIN"); ev:SetScript("OnEvent", Announce)
end
