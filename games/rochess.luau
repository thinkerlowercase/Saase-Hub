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
    local chance = tab:CreateText({text = "Estimated win chance: waiting for a game"})
    local function setStatus(message)
        -- A display failure must never terminate the autoplay worker.
        pcall(function() status:Set(message) end)
    end
    tab:CreateText({text = "Standard chess: online and bot games. Supports castling, en passant and all promotions."})
    local lastSession, lastPly, retryAt
    local progress = {phase = "starting", moves = 0}
    hub.rochess = progress
    local chanceSession, chanceKey
    local function updateChance()
        local session = app.session
        local key = session and table.concat({tostring(session.version), tostring(session.over),
            tostring(session.result), tostring(session.myColor)}, "|") or "none"
        if chanceSession == session and chanceKey == key then return end
        local message = "Estimated win chance: waiting for a game"
        progress.winChance = nil
        if session and not session.variant and (session.kind == "online" or session.kind == "bot")
            and (session.myColor == 1 or session.myColor == -1) then
            local result = session.result
            if session.over and result == "1/2-1/2" then
                message = "Game drawn"
            elseif session.over and (result == "1-0" or result == "0-1") then
                local won = (result == "1-0") == (session.myColor == 1)
                progress.winChance = won and 100 or 0
                message = won and "Win chance: 100% | You won" or "Win chance: 0% | You lost"
            elseif not session.over then
                -- evaluate() scores for the side to move; show the local player's side.
                -- RoChess's own cpToWin converts centipawns to a rough percentage.
                local cp = bot.evaluate(session.engine) * session.engine.side * session.myColor
                local percent = bot.cpToWin(cp)
                progress.winChance = percent
                message = string.format("Estimated win chance: %.1f%% | Eval: %+.2f", percent, cp / 100)
            end
        end
        local ok = pcall(function() chance:Set(message) end)
        if ok then chanceSession, chanceKey = session, key end
    end
    local cache, cacheOrder = {}, {}
    local profile = {depth = 4, time = 0.035, rating = 3000, noise = 0, blunder = 0}
    local function chooseMove(session, cancelled)
        local legal = session.engine:legalMoves()
        if #legal == 0 then return nil end
        if #legal == 1 then return session.engine:moveToUci(legal[1]), {source = "forced"} end
        local fen, moves = session:searchArgs()
        -- Include the full history: identical boards can have different repetition draws.
        local key = (fen or Engine.START_FEN) .. "|" .. table.concat(moves, " ")
        local cached = cache[key]
        if cached and session.engine:moveFromUci(cached.uci) then
            return cached.uci, {source = "cached", depth = cached.depth}
        end
        -- RoChess already ships an opening book. Its think() checks that before searching.
        -- Search.checkTime yields across frames when slice is enabled. Keep this
        -- short search synchronous; its deadline still limits computation.
        local uci, info = bot.think(fen, moves, profile, {cancelled = cancelled, slice = false})
        if not cancelled() and uci and session.engine:moveFromUci(uci) then
            if not cache[key] then table.insert(cacheOrder, key) end
            cache[key] = {uci = uci, depth = info and info.depth}
            if #cacheOrder > 256 then cache[table.remove(cacheOrder, 1)] = nil end
        end
        return uci, info
    end
    task.spawn(function()
        while hub.alive do
            progress.phase = "checking"
            progress.tick = os.clock()
            local ok, err = pcall(function()
                pcall(updateChance)
                if not enabled then setStatus("Autoplay: off"); return end
                local session = app.session
                if not session or session.over or (session.kind ~= "online" and session.kind ~= "bot") then
                    setStatus("Autoplay: waiting for a game"); return
                end
                if session.variant then setStatus("Autoplay: choose standard chess"); return end
                if not session:isMyTurn() then setStatus("Autoplay: opponent's turn"); return end
                if session.viewPly ~= #session.ucis then setStatus("Autoplay: return to the live board"); return end
                local ply, token = #session.ucis, generation
                if lastSession == session and lastPly == ply and os.clock() < retryAt then return end
                local function cancelled()
                    return not hub.alive or not enabled or generation ~= token or app.session ~= session
                        or session.over or #session.ucis ~= ply or not session:isMyTurn()
                end
                setStatus("Autoplay: thinking...")
                progress.phase = "searching"
                local started = os.clock()
                local uci, info = chooseMove(session, cancelled)
                progress.phase = "validating"
                local elapsed = math.floor((os.clock() - started) * 1000 + 0.5)
                if cancelled() then return end
                local move = uci and session.engine:moveFromUci(uci)
                if not move then setStatus("Autoplay: no legal move"); return end
                -- Resolve against the live position again after the yielding search.
                local from, to = Engine.moveSquares64(move)
                lastSession, lastPly, retryAt = session, ply, os.clock() + 3
                -- Game callbacks can change the calling thread's capabilities.
                -- Keep that thread separate from the UI and autoplay worker.
                local finished, submitted, accepted
                task.spawn(function()
                    submitted, accepted = pcall(app.onBoardMove, from, to, Engine.movePromo(move), false)
                    finished = true
                end)
                while not finished and hub.alive do task.wait() end
                if not hub.alive then return end
                if not submitted then error(accepted) end
                progress.phase = "submitted"
                progress.moves += accepted and 1 or 0
                progress.lastMove = uci
                setStatus(accepted and ("Autoplay: " .. uci .. " | " .. elapsed .. " ms" .. (info and info.depth and (" | depth " .. info.depth) or ""))
                    or "Autoplay: move pending; retrying")
            end)
            if not ok and hub.alive then progress.error = tostring(err); setStatus("Autoplay: " .. tostring(err)) end
            task.wait()
        end
    end)
    tab:Select()
end
