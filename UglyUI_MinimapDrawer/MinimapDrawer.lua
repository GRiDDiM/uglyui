-- UglyUI - minimap button drawer
-- Gathers other addons' minimap buttons into one pop-out drawer that opens when you hover the
-- UglyUI minimap button, so the minimap stays clean.

local ns = UglyUI
if not ns then return end
local db

local M = {
    key = "drawer",
    defaults = { enabled = true, perRow = 5, side = "left" },
}
ns.RegisterModule(M)
ns.DRAWER_SIDES = { "left", "right", "below" }

-- Blizzard's own minimap pieces are never collected
local BLIZZ_PREFIX = { "MiniMap", "Minimap", "GameTime", "TimeManager", "QueueStatus", "Garrison", "Expansion",
                       "AddonCompartment", "UglyUI", "HybridMinimap", "GuildInstance", "LFG", "Battlefield" }

local drawer = CreateFrame("Frame", "UglyUIMinimapDrawer", UIParent)
drawer:SetFrameStrata("HIGH")
drawer:SetClampedToScreen(true)
drawer:Hide()
drawer.edge = drawer:CreateTexture(nil, "BACKGROUND", nil, -2)
drawer.edge:SetAllPoints()
drawer.bg = drawer:CreateTexture(nil, "BACKGROUND", nil, -1)
drawer.bg:SetPoint("TOPLEFT", 2, -2)
drawer.bg:SetPoint("BOTTOMRIGHT", -2, 2)
drawer.empty = drawer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
drawer.empty:SetPoint("CENTER")
drawer.empty:SetText("No other minimap buttons")

local collected, known = {}, {}

local function IsBlizzard(name)
    for _, p in ipairs(BLIZZ_PREFIX) do if name:sub(1, #p) == p then return true end end
    return false
end

local function Collect()
    if not db or not db.drawer.enabled or InCombatLockdown() then return end
    local sources = { Minimap, MinimapBackdrop, MinimapCluster }
    for _, src in ipairs(sources) do
        if src and src.GetChildren then
            for _, b in ipairs({ src:GetChildren() }) do
                local name = b:GetName()
                local ok, w = pcall(b.GetWidth, b)
                if name and not known[b] and not IsBlizzard(name) and b:IsObjectType("Button")
                    and ok and w and w > 10 and w < 48 and not (b.IsProtected and b:IsProtected()) then
                    known[b] = true
                    collected[#collected + 1] = b
                    b:SetParent(drawer)
                    b:ClearAllPoints()
                    b.uglySetPoint = b.SetPoint
                    b.SetPoint = function() end          -- stop the button from snapping back around the minimap
                    b.ClearAllPoints = function() end
                    if b.RegisterForDrag then b:RegisterForDrag() end
                    b:SetScript("OnDragStart", nil)
                    b:SetScript("OnDragStop", nil)
                    b:HookScript("OnLeave", function() drawer.leaveT = GetTime() end)
                end
            end
        end
    end
end

local function Layout()
    local per = db.drawer.perRow
    local size, gap = 32, 4
    local shown = 0
    for _, b in ipairs(collected) do
        if b:IsShown() or b.uglyForce then
            shown = shown + 1
            local col, row = (shown - 1) % per, math.floor((shown - 1) / per)
            b.uglySetPoint(b, "TOPLEFT", drawer, "TOPLEFT", 6 + col * (size + gap), -6 - row * (size + gap))
            b:SetFrameStrata("HIGH")
            b:SetFrameLevel(drawer:GetFrameLevel() + 5)
        end
    end
    local cols = math.max(1, math.min(per, shown))
    local rows = math.max(1, math.ceil(shown / per))
    drawer:SetSize(cols * (size + gap) + 8, rows * (size + gap) + 8)
    if shown == 0 then drawer:SetSize(170, 30) end
    drawer.empty:SetShown(shown == 0)
    local r, g, b = ns.BorderRGB()
    drawer.edge:SetColorTexture(r, g, b, 0.95)
    drawer.bg:SetColorTexture(0.03, 0.03, 0.05, 0.94)
end

local function Anchor(btn)
    drawer:ClearAllPoints()
    local side = db.drawer.side
    if side == "right" then drawer:SetPoint("TOPLEFT", btn, "TOPRIGHT", 4, 0)
    elseif side == "below" then drawer:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -4)
    else drawer:SetPoint("TOPRIGHT", btn, "TOPLEFT", -4, 0) end
end

function ns.OpenDrawer(btn)
    db = ns.GetDB()
    if not db.drawer.enabled then return end
    Collect()
    Layout()
    Anchor(btn)
    drawer.owner = btn
    drawer.leaveT = nil
    drawer:Show()
end

-- close shortly after the mouse leaves both the button and the drawer
drawer:SetScript("OnUpdate", function(self)
    local over = self:IsMouseOver() or (self.owner and self.owner:IsMouseOver())
    if over then self.leaveT = nil return end
    self.leaveT = self.leaveT or GetTime()
    if GetTime() - self.leaveT > 0.4 then self:Hide() end
end)

function ns.DrawerCount() return #collected end

function M.apply()
    db = ns.GetDB()
    if db.drawer.enabled then
        C_Timer.After(3, Collect)        -- other addons create their buttons a little after login
        C_Timer.After(10, Collect)
    end
end
