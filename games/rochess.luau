-- Standard chess autoplay using RoChess's legal move generator and search.
return function(hub)
    local HttpService = game:GetService("HttpService")
    local app = require(game.ReplicatedStorage.ChessClient.App)
    local bot = require(game.ReplicatedStorage.Chess.Bot)
    local Engine = require(game.ReplicatedStorage.Chess.Engine)
    -- Keep our evaluation and transposition table separate from the game's bot.
    local analysisBot = bot
    local pawnEvaluation = false
    local function installPawnEvaluation()
        assert(debug and debug.getupvalues and debug.setupvalue, "Evaluator editing unavailable")
        local copy = game.ReplicatedStorage.Chess.Bot:Clone()
        copy.Name = "SaaseChessAnalysis"
        copy.Parent = game.ReplicatedStorage.Chess
        local ok, isolated = pcall(require, copy)
        copy:Destroy()
        assert(ok and isolated ~= bot, "Independent engine unavailable")
        local original = isolated.evaluate
        local whiteFront, whiteBack, blackFront, blackBack = {}, {}, {}, {}
        local pawns = {}
        local advance = Engine.SQUARES[9] - Engine.SQUARES[1]
        local bonuses = {0, 0, 8, 18, 40, 85, 170, 0}
        local function evaluate(engine)
            local board = engine.board
            table.clear(pawns)
            for file = 1, 8 do
                whiteFront[file], whiteBack[file] = -1, 8
                blackFront[file], blackBack[file] = 8, -1
            end
            local phase = 0
            for index = 1, 64 do
                local square = Engine.SQUARES[index]
                local piece = board[square]
                local kind = math.abs(piece)
                if kind == 1 then
                    pawns[#pawns + 1] = index
                    local file, rank = (index - 1) % 8 + 1, (index - 1) // 8
                    if piece == 1 then
                        whiteFront[file] = math.max(whiteFront[file], rank)
                        whiteBack[file] = math.min(whiteBack[file], rank)
                    else
                        blackFront[file] = math.min(blackFront[file], rank)
                        blackBack[file] = math.max(blackBack[file], rank)
                    end
                elseif kind >= 2 and kind <= 5 then
                    phase += kind == 5 and 4 or (kind == 4 and 2 or 1)
                end
            end
            local extra = 0
            local endgame = 1 + (1 - math.min(phase, 24) / 24) * 0.5
            for _, index in pawns do
                local square = Engine.SQUARES[index]
                local color = board[square]
                local file, rank = (index - 1) % 8 + 1, (index - 1) // 8
                local progress = color == 1 and rank or 7 - rank
                local front = color == 1 and whiteFront[file] or blackFront[file]
                local passed = front == rank
                for adjacent = math.max(1, file - 1), math.min(8, file + 1) do
                    if (color == 1 and blackBack[adjacent] > rank)
                        or (color == -1 and whiteBack[adjacent] < rank) then passed = false end
                end
                if passed then
                    local step = advance * color
                    local bonus = bonuses[progress + 1] * endgame
                    local blocker = board[square + step]
                    if blocker ~= 0 then
                        -- A solid blockade reduces the pawn's practical threat.
                        bonus *= math.sign(blocker) == -color and 0.35 or 0.6
                    else
                        if board[square - step - 1] == color or board[square - step + 1] == color then
                            bonus += progress * 5
                        end
                        if board[square - 1] == color or board[square + 1] == color then bonus *= 1.2 end
                        if progress >= 5 and not engine:isAttacked(square + step, -color) then
                            bonus += (progress - 4) * 25
                        end
                    end
                    extra += color * bonus
                end
            end
            return original(engine) + math.floor(extra) * engine.side
        end
        local bindings = 0
        for _, fn in isolated.Search do
            if type(fn) == "function" then
                for index, value in debug.getupvalues(fn) do
                    if value == original then debug.setupvalue(fn, index, evaluate); bindings += 1 end
                end
            end
        end
        assert(bindings > 0, "Evaluation binding unavailable")
        isolated.evaluate = evaluate
        isolated.clearTT()
        analysisBot, pawnEvaluation = isolated, true
    end
    local evaluationOK, evaluationError = pcall(installPawnEvaluation)
    local path = "Saase hub/" .. tostring(game.GameId) .. ".rochess.json"
    local enabled = false
    local moveDelay = 1
    local memes = {bongcloud = false, mega = false}
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        enabled = saved.autoplay == true
        memes.bongcloud = saved.bongcloud == true
        memes.mega = saved.mega == true
        if type(saved.moveDelay) == "number" and saved.moveDelay == saved.moveDelay then
            moveDelay = math.clamp(math.floor(saved.moveDelay + 0.5), 1, 10)
        end
    end)
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode({autoplay = enabled,
            bongcloud = memes.bongcloud, mega = memes.mega, moveDelay = moveDelay})) end)
    end
    local tab = hub:CreateFunctionTab("Main", "crown")
    local index = table.find(hub.functionChildren, tab)
    if index then table.remove(hub.functionChildren, index) end
    table.insert(hub.functionChildren, 1, tab)
    for order, child in hub.functionChildren do child.topbarItem.LayoutOrder = 19 + order end
    local generation = 0
    tab:CreateToggle({name = "Autoplay", value = enabled, callback = function(value)
        enabled = value
        generation += 1
        save()
    end})
    tab:CreateSlider({name = "Thinking time (seconds)", range = {1, 10}, increment = 1,
        value = moveDelay, callback = function(value)
            moveDelay = math.clamp(math.floor(value + 0.5), 1, 10)
            generation += 1
            save()
        end})
    tab:CreateText({text = "Thinking time is used for engine calculation. Higher values allow deeper search."})
    tab:CreateText({text = pawnEvaluation and "Passed-pawn defence: active"
        or "Passed-pawn defence unavailable; using the original evaluator"})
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
    progress.pawnEvaluation = pawnEvaluation
    if not evaluationOK then progress.evaluationError = tostring(evaluationError) end
    local memeTab = hub:CreateFunctionTab("Meme", "smile")
    for _, entry in {{"Bongcloud", "bongcloud"}, {"Mega Bongcloud", "mega"}} do
        local key = entry[2]
        memeTab:CreateToggle({name = entry[1], value = memes[key], callback = function(value)
            memes[key] = value
            save()
        end})
    end
    memeTab:CreateText({text = "Uses Autoplay. Changes apply next round. Mega takes priority if both are on."})
    local memeStatus = memeTab:CreateText({text = "Meme: waiting for next round"})
    local lines = {
        bongcloud = {"e2e4", "e1e2"},
        mega = {"f2f3", "c2c3", "e1f2", "f2e3", "e3d3", "d3c2", "d1e1", "c2d1"},
    }
    local roundKey, round
    local function identify(session)
        return session and (session.kind == "online" and session.id or session)
    end
    -- Loading or changing settings during an existing game must not inject an opening.
    if app.session and not app.session.over then
        roundKey = identify(app.session)
        round = {message = "Meme: changes apply next round"}
    end
    local function observeRound(session)
        if not session or session.over or (session.kind ~= "online" and session.kind ~= "bot") then return end
        local key = identify(session)
        if key ~= roundKey then
            roundKey = key
            local mode = memes.mega and "mega" or (memes.bongcloud and "bongcloud" or nil)
            if session.variant or #session.ucis ~= 0 or (session.startFen and session.startFen ~= Engine.START_FEN) then mode = nil end
            round = {mode = mode, message = mode and ("Meme: " .. (mode == "mega" and "Mega Bongcloud" or "Bongcloud")) or "Meme: off this round"}
        end
        if round then pcall(function() memeStatus:Set(round.message) end) end
    end
    local function memeMove(session)
        if not round or not round.mode then return nil end
        local line = lines[round.mode]
        local function orient(uci)
            if session.myColor == -1 then
                return (uci:gsub("%d", function(rank) return tostring(9 - tonumber(rank)) end))
            end
            return uci
        end
        local ownMoves = 0
        for ply = session.myColor == 1 and 1 or 2, #session.ucis, 2 do
            ownMoves += 1
            if ownMoves <= #line and session.ucis[ply] ~= orient(line[ownMoves]) then
                round.mode = nil; round.message = "Meme: opening interrupted; normal autoplay"
                return nil
            end
        end
        local nextUci = line[ownMoves + 1]
        if not nextUci then
            round.mode = nil; round.message = "Meme: opening complete; normal autoplay"
            return nil
        end
        nextUci = orient(nextUci)
        if not session.engine:moveFromUci(nextUci) then
            round.mode = nil; round.message = "Meme: move blocked; normal autoplay"
            return nil
        end
        return nextUci, {source = "meme"}
    end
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
                local cp = analysisBot.evaluate(session.engine) * session.engine.side * session.myColor
                local percent = bot.cpToWin(cp)
                progress.winChance = percent
                message = string.format("Estimated win chance: %.1f%% | Eval: %+.2f", percent, cp / 100)
            end
        end
        local ok = pcall(function() chance:Set(message) end)
        if ok then chanceSession, chanceKey = session, key end
    end
    local cache, cacheOrder = {}, {}
    local function searchPosition(fen, moves, cancelled, budget)
        local engine = analysisBot.buildEngine(fen, moves)
        if bot.onSearch then pcall(bot.onSearch, engine) end
        if not fen or fen == Engine.START_FEN then
            local book = bot.bookMove(moves, {rating = 3000})
            if book and engine:moveFromUci(book) then return book, {book = true} end
        end
        local search = analysisBot.Search.new(engine)
        local started = os.clock()
        search.cancelled = cancelled
        search.slice = 0.006
        search.sliceStart = started
        search.deadline = started + budget
        search.useQs = true
        local best, score, completed = nil, nil, 0
        for depth = 1, 64 do
            if cancelled() or os.clock() >= search.deadline then break end
            search.rootBest = 0
            local value = search:negamax(depth, -32000, 32000, 0, false)
            if search.stop or cancelled() then break end
            if search.rootBest ~= 0 then
                best, score, completed = search.rootBest, value, depth
            end
            if math.abs(value) >= 29800 then break end
        end
        -- An interrupted root search may have examined only some legal moves.
        -- Keep the best move from the last fully completed depth instead.
        best = best or engine:legalMoves()[1]
        return best and engine:moveToUci(best), {score = score, depth = completed,
            nodes = search.nodes, time = os.clock() - started}
    end
    local function chooseMove(session, cancelled, budget)
        local meme, memeInfo = memeMove(session)
        if meme then return meme, memeInfo end
        local legal = session.engine:legalMoves()
        if #legal == 0 then return nil end
        if #legal == 1 then return session.engine:moveToUci(legal[1]), {source = "forced"} end
        local fen, moves = session:searchArgs()
        -- Include the full history: identical boards can have different repetition draws.
        local key = (fen or Engine.START_FEN) .. "|" .. table.concat(moves, " ") .. "|" .. tostring(budget)
        local cached = cache[key]
        if cached and session.engine:moveFromUci(cached.uci) then
            return cached.uci, {source = "cached", depth = cached.depth, score = cached.score}
        end
        -- RoChess already ships an opening book. Its think() checks that before searching.
        -- Iterative deepening, quiescence, move ordering and the transposition
        -- table are supplied by RoChess. Yield so long searches stay cancellable.
        local uci, info = searchPosition(fen, moves, cancelled, budget)
        if not cancelled() and uci and session.engine:moveFromUci(uci) then
            if not cache[key] then table.insert(cacheOrder, key) end
            cache[key] = {uci = uci, depth = info and info.depth, score = info and info.score}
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
                observeRound(app.session)
                if not enabled then setStatus("Autoplay: off"); return end
                local session = app.session
                if not session or session.over or (session.kind ~= "online" and session.kind ~= "bot") then
                    setStatus("Autoplay: waiting for a game"); return
                end
                if session.variant then setStatus("Autoplay: choose standard chess"); return end
                if not session:isMyTurn() then setStatus("Autoplay: opponent's turn"); return end
                if session.viewPly ~= #session.ucis then setStatus("Autoplay: return to the live board"); return end
                local ply, token, version = #session.ucis, generation, session.version
                if lastSession == session and lastPly == ply and os.clock() < retryAt then return end
                local function cancelled()
                    return not hub.alive or not enabled or generation ~= token or app.session ~= session
                        or session.over or #session.ucis ~= ply or not session:isMyTurn()
                        or session.version ~= version or session.viewPly ~= ply
                end
                local budget = moveDelay
                setStatus("Autoplay: calculating (up to " .. budget .. "s)...")
                progress.phase = "searching"
                local started = os.clock()
                local uci, info = chooseMove(session, cancelled, budget)
                if cancelled() then return end
                progress.searchSeconds = os.clock() - started
                progress.depth = info and info.depth
                progress.score = info and info.score
                -- Book/forced moves and early search exits still respect the
                -- selected turn duration, without adding a second delay.
                progress.phase = "waiting"
                while session.kind ~= "bot" and os.clock() - started < budget do
                    if cancelled() then return end
                    setStatus(string.format("Autoplay: move ready | %.1fs remaining", budget - (os.clock() - started)))
                    task.wait(0.1)
                end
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
