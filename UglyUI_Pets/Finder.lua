-- UglyUI - Ugly Pets: who's looking for a pet battle, anywhere in the world (a tab on the Ugly Board)
-- /upets find opens the list, /upets looking puts you on it. You're on it for as long as you're logged in, up to 2 hours.

local ns = UglyUI
if not (ns and ns.Net and ns.BoardAdd) then return end
local Net, UI = ns.Net, ns.BoardUI
local KIND = "battle"
local function Opt() local db = ns.GetDB() return db and type(db.pets) == "table" and db.pets or {} end

local function Looking(on)
    if on == nil then on = not Net.IsOpen(KIND) end
    if not on then Net.Close(KIND) return end
    if not ns.PETS_PACK then ns.P("pet battles need the |cffffd200Ugly Pets Pack|r addon. Get it where you got UglyUI.") return end
    Net.Open(KIND, { fields = function() return (Opt().pet or "uggo") .. "|" .. (Opt().style == "classic" and "c" or "w") end,
        busy = function() return ns.Truthy(UnitAffectingCombat("player")) end })
    ns.P("you're on the pet battle list. Anyone looking can challenge you.")
    local o = {}
    ns.petLooking = o
    C_Timer.After(7200, function() if ns.petLooking == o and Net.IsOpen(KIND) then Net.Close(KIND) ns.P("took you off the pet battle list after two hours.") end end)
end
ns.PetsLooking = Looking

Net.Register(KIND, {
    hear = function(e)   -- so the challenge knows them, and their pet shows by their nameplate
        local pet = e.f[1]
        if ns.PetsUsers then
            local u = ns.PetsUsers[e.who] or {}
            u.pet, u.style, u.pack, u.ver, u.sender, u.t = pet ~= "" and pet or "uggo", e.f[2] or "w", true, u.ver or 1, e.sender, GetTime()
            ns.PetsUsers[e.who] = u
        end
    end,
})

ns.BoardAdd({
    key = KIND, module = "pets", name = "Battles", order = 1, icon = "Interface\\Icons\\Ability_Hunter_BeastCall",
    modes = { { "find", "Find a battle" } },
    bell = { label = "Pet battle", test = function() return function() return true end end },
    build = { find = function(p)
        p.go = UI.Btn(p, 230, 24, "", function() Looking() ns.BoardRefresh() end,
            "Puts you on this list for everyone with UglyUI and the Ugly Pets Pack. They can challenge you until you turn it off.")
        p.go:SetPoint("TOPLEFT", 0, -2)
        p.team = UI.Btn(p, 150, 24, "My team & practice", function() if ns.PetsSyncCommand then ns.PetsSyncCommand("practice") end end)
        p.team:SetPoint("LEFT", p.go, "RIGHT", 6, 0)
        return 32
    end },
    update = { find = function(p)
        local on = Net.IsOpen(KIND)
        p.go.t:SetText(on and "You're on the list - take me off" or "I'm looking for a battle")
        p.go:Lit(on)
    end },
    rows = { find = function()
        local out, list = {}, Net.List(KIND)
        table.sort(list, function(a, b) if a.state ~= b.state then return a.state > b.state end return a.who < b.who end)
        for _, e in ipairs(list) do
            local def = ns.PETS_BY_KEY and ns.PETS_BY_KEY[e.f[1]]
            local d = { icon = "Interface\\Icons\\Ability_Hunter_BeastCall", name = UI.Who(e), right = "",
                info = ("%s  -  level %d, %s"):format(def and def.name or "a pet", e.level, e.state == "b" and "busy right now" or "ready"), dim = e.state == "b" }
            d.b1 = { "Battle!", function()
                if ns.PetBattleChallenge then ns.PetBattleChallenge(e.sender) else ns.P("pet battles need the |cffffd200Ugly Pets Pack|r addon.") end end }
            d.b2 = { "Whisper", function() UI.Whisper(e.who) end }
            out[#out + 1] = d
        end
        return out, "Nobody's looking right now.\n\nPut yourself on the list and leave it on while you play. It works anywhere in the world, and you get the challenge wherever you are."
    end },
    foot = { find = "Both players need the Ugly Pets Pack. |cffffd200/upets find|r opens this list." },
})

local base = SlashCmdList.UGLYUIPETS
if base then
    SlashCmdList.UGLYUIPETS = function(msg)
        local cmd = (msg or ""):lower():match("^%s*(%S*)")
        if cmd == "find" then ns.ShowBoard(KIND) elseif cmd == "looking" or cmd == "lfb" then Looking() else base(msg) end
    end
end
