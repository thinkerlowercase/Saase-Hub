-- Saase hub: load shared UI and select game by universe ID.
local root = "https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/"
local ui = loadstring(game:HttpGet(root .. "base.luau"))()
local games = {
    [10778530294] = {name = "FPV Simulator [BETA] [REALISTIC]", module = "games/10778530294.luau"},
}
local entry = games[game.GameId]
local name = entry and entry.name or "Universal"
if not entry then
    pcall(function() name = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
end
local hub = ui.new(name)
if entry then
    local ok, err = pcall(function()
        loadstring(game:HttpGet(root .. entry.module))()(hub)
    end)
    if not ok then hub:Notify("Game module failed: " .. tostring(err)) end
end
print("Saase hub ready", game.GameId, game.PlaceId)
return hub

