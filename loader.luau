-- Saase hub: load shared UI and select game by universe ID.
local root = "https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/"
local revision = game:GetService("HttpService"):GenerateGUID(false)
local ui = loadstring(game:HttpGet(root .. "base.luau?v=" .. revision))()
local games = {
    [10773183245] = {module = "games/intercept.luau"}, -- Project Intercept
    [9588553716] = {module = "games/skyfront.luau"}, -- Skyfront: Military Flight Sim
    [10775691788] = {module = "games/eggspace.luau", revision = "33101dd092a51370a8bfbe5c55f79dbc9a81aa30"}, -- Throw An Egg Into Space
    [10776896401] = {module = "games/upgrade.luau"}, -- +1 UPGRADE PER KILL
    [10773907070] = {module = "games/rochess.luau"}, -- RoChess
    [111958650] = {module = "games/arsenal.luau"}, -- Arsenal
    [10778253508] = {module = "games/planeng.luau"}, -- PlaneNG
    [66654135] = {module = "games/mm2.luau"}, -- Murder Mystery 2
    [10778530294] = {module = "games/fpv.luau"},
}
local entry = games[game.GameId]
local name = "Game " .. tostring(game.GameId)
pcall(function() name = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
local hub = ui.new(name)
if entry then
    local ok, err = pcall(function()
        local moduleRoot = entry.revision and ("https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/" .. entry.revision .. "/") or root
        loadstring(game:HttpGet(moduleRoot .. entry.module .. "?v=" .. revision))()(hub)
    end)
    if not ok then hub:Notify("Game module failed: " .. tostring(err)) end
else
    local invite = "https://discord.gg/rhDJ5UCwYn"
    local function copyInvite()
        local copy = setclipboard or toclipboard
        local ok = copy and pcall(copy, invite)
        hub:Notify(ok and "Discord invite copied" or ("Discord: " .. invite))
    end
    hub.functions:CreateText({text = "Not supported for now"})
    hub.functions:CreateButton({name = "Copy Discord invite", callback = copyInvite})
    hub.functions:Select()
    task.delay(1, function()
        if hub.alive then hub.window:Popup({title = "Not supported for now",
            content = name .. " has no game-specific functions yet.",
            options = {{text = "Copy Discord invite", callback = copyInvite}, {text = "Close"}}}) end
    end)
end
print("Saase hub ready", game.GameId, game.PlaceId)
return hub


