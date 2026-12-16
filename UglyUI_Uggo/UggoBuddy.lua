-- UglyUI - Uggo Buddy moved: the little walking Uggo is now the Ugly Pets module (UglyUI_Pets), where Uggo is the
-- default pet and there are more to pick from (/ugly > Pets). "/uggo buddy ..." still works and is passed on to /upets.
local ns = UglyUI
if not ns then return end

local base = SlashCmdList.UGLYUIUGGO
if base then
    SlashCmdList.UGLYUIUGGO = function(msg)
        local rest = (msg or ""):match("^%s*[Bb][Uu][Dd][Dd][Yy]%s*(.*)$")
        if rest then
            if ns.PetsCommand then ns.PetsCommand(rest)
            else ns.P("Uggo's walking buddy lives in the Ugly Pets module now: switch it on in /ugly > Modules.") end
            return
        end
        return base(msg)
    end
end
