-- Ugly Uggo AI - the extra answers (UggoAIData.lua, generated from the Uggo dataset: don't edit it by hand) go in
-- through Uggo's knowledge-pack hook, the same way any other answer pack would.
-- Everything here is offline text. Nothing is downloaded, sent or run.
local DATA = UGGOAI_DATA or { entries = {}, synonyms = {} }
local pack = { id = "uggoai", name = "Ugly Uggo AI", version = DATA.version, entries = DATA.entries or {}, synonyms = DATA.synonyms or {} }
UGGO_KB_PACKS = UGGO_KB_PACKS or {}
table.insert(UGGO_KB_PACKS, pack)

SLASH_UGGOAI1 = "/uggoai"
SlashCmdList.UGGOAI = function()
    local f = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(f, "UggoAI", "Version")
    local n = UglyUI and UglyUI.UGGO_KB and #UglyUI.UGGO_KB or 0
    print(("|cffb36bffUgly Uggo AI|r v%s: %d built-in answers, %d extra, knowledge v%s. /uggo to talk to him.")
        :format(ok and v or "?", n, #pack.entries, pack.version or "?"))
end
