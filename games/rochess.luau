-- Standard chess autoplay using RoChess's legal move generator and search.
return function(hub)
    local HttpService = game:GetService("HttpService")
    local app = require(game.ReplicatedStorage.ChessClient.App)
    local bot = require(game.ReplicatedStorage.Chess.Bot)
    local Engine = require(game.ReplicatedStorage.Chess.Engine)
    local path = "Saase hub/" .. tostring(game.GameId) .. ".rochess.json"
    local enabled = false
    pcall(function()
        enabled = HttpService:JSONDecode(readfile(path)).autoplay == true
    end)
    local tab = hub:CreateFunctionTab("Main", "crown")
    local index = table.find(hub.functionChildren, tab)
    if index then table.remove(hub.functionChildren, index) end
    table.insert(hub.functionChildren, 1, tab)
    for order, child in hub.functionChildren do child.topbarItem.LayoutOrder = 19 + order end
    local generation = 0
    tab:CreateToggle({name = "Autoplay", value = enabled, callback = function(value)
        enabled = value
        generation += 1
        pcall(function() writefile(path, HttpService:JSONEncode({autoplay = enabled})) end)
    end})
    local status = tab:CreateText({text = "Autoplay: off"})
    tab:CreateText({text = "Standard chess: online and bot games. Supports castling, en passant and all promotions."})
    local lastSession, lastPly, retryAt
    task.spawn(function()
        while hub.alive do
            local ok, err = pcall(function()
                if not enabled then status:Set("Autoplay: off"); return end
                local session = app.session
                if not session or session.over or (session.kind ~= "online" and session.kind ~= "bot") then
                    status:Set("Autoplay: waiting for a game"); return
                end
                if session.variant then status:Set("Autoplay: choose standard chess"); return end
                if not session:isMyTurn() then status:Set("Autoplay: opponent's turn"); return end
                if session.viewPly ~= #session.ucis then status:Set("Autoplay: return to the live board"); return end
                local ply, token = #session.ucis, generation
                if lastSession == session and lastPly == ply and os.clock() < retryAt then return end
                local function cancelled()
                    return not hub.alive or not enabled or generation ~= token or app.session ~= session
                        or session.over or #session.ucis ~= ply or not session:isMyTurn()
                end
                status:Set("Autoplay: thinking...")
                local fen, moves = session:searchArgs()
                local uci, info = bot.think(fen, moves,
                    {depth = 20, time = 1, rating = 3000, noise = 0, blunder = 0},
                    {cancelled = cancelled, slice = 0.005})
                if cancelled() then return end
                local move = uci and session.engine:moveFromUci(uci)
                if not move then status:Set("Autoplay: no legal move"); return end
                -- Resolve against the live position again after the yielding search.
                local from, to = Engine.moveSquares64(move)
                lastSession, lastPly, retryAt = session, ply, os.clock() + 3
                local accepted = app.onBoardMove(from, to, Engine.movePromo(move), false)
                status:Set(accepted and ("Autoplay: " .. uci .. (info and info.depth and (" | depth " .. info.depth) or ""))
                    or "Autoplay: move pending; retrying")
            end)
            if not ok and hub.alive then status:Set("Autoplay: " .. tostring(err)) end
            task.wait(0.25)
        end
    end)
    tab:Select()
end
