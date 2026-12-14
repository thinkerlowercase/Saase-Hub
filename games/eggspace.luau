-- Throw An Egg Into Space: remote automation with normal character movement.
return function(hub)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local HttpService = game:GetService("HttpService")
    local player = Players.LocalPlayer
    local remotes = game.ReplicatedStorage:WaitForChild("Remotes")
    local remote = remotes:WaitForChild("Act")
    local shared = game.ReplicatedStorage:WaitForChild("Shared")
    local Config = require(shared.Config)
    local Trails = require(shared.Trails)
    local Daily = require(shared.Daily)
    local Quests = require(shared.Quests)
    local Advent = require(shared.Advent)
    local PlayGifts = require(shared.PlayGifts)
    local Presents = require(shared.Presents)
    local Forever = require(shared.Forever)
    local State = require(player.PlayerScripts:WaitForChild("TossClient").State)
    local Hud = require(player.PlayerScripts.TossClient.Hud)
    local originalToast = Hud.toast
    local function filteredToast(message, ...)
        if type(message) == "string" then
            local lower = message:lower()
            if lower:find("best pets", 1, true) and (lower:find("already", 1, true) or lower:find("equipped", 1, true)) then
                return
            end
        end
        return originalToast(message, ...)
    end
    Hud.toast = filteredToast
    local cfg = {autoThrow = false, autoPlace = false, autoBench = false, autoTrail = false, walkingXP = false, autoRewards = false}
    local path = "Saase hub/10775691788.main.json"
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        for key in cfg do
            if type(saved[key]) == "boolean" then cfg[key] = saved[key] end
        end
    end)
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode(cfg)) end)
    end
    local main = hub:CreateFunctionTab("Main", "egg")
    local index = table.find(hub.functionChildren, main)
    if index then table.remove(hub.functionChildren, index) end
    table.insert(hub.functionChildren, 1, main)
    for order, child in hub.functionChildren do child.topbarItem.LayoutOrder = 19 + order end

    local session, xp = nil, nil
    local nextThrow, nextXP, nextPlace, nextBuy, nextCollect = 0, 0, 0, 0, 0
    local frame = 1 / 60
    local completed, perfect, lastRating = 0, 0, "none"
    local lastError, lastTrail, lastBench = "", "waiting", "waiting"
    local connections = {}
    local initialStrength = player:GetAttribute("Strength") or 0
    local active = true
    local placedSignature
    local function petSignature()
        local data = State.data
        if not data then return nil end
        return HttpService:JSONEncode({bag = data.Bag, line = data.Line, slots = data.Slots})
    end
    local function characterParts()
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if root and humanoid and humanoid.Health > 0 then return root, humanoid end
    end
    local function stopXP()
        if xp then
            xp = nil
            remote:FireServer("bench", false)
        end
    end
    local function cancelThrow()
        if session then
            session = nil
            remote:FireServer("cancel")
            nextThrow = os.clock() + 2
        end
    end
    local function toggle(name, key, onChange)
        main:CreateToggle({name = name, value = cfg[key], callback = function(value)
            cfg[key] = value
            save()
            if onChange then onChange(value) end
        end})
    end
    toggle("Auto throw", "autoThrow", function(value)
        if not value then cancelThrow() end
    end)
    main:CreateText({text = "Throws repeatedly and aims for perfect timing. You can move and look around normally."})
    toggle("Auto place best pets", "autoPlace")
    main:CreateButton({name = "Place best pets", callback = function() remote:FireServer("equipBest") end})
    main:CreateText({text = "Keeps your strongest pets in your pen."})
    toggle("Auto upgrade bench", "autoBench")
    toggle("Auto upgrade trail", "autoTrail")
    main:CreateText({text = "Buys affordable upgrades with cash and equips your best trail. Bench upgrades come first."})
    toggle("Auto claim rewards", "autoRewards")
    main:CreateText({text = "Claims ready rewards and collects pet income."})
    toggle("Auto XP", "walkingXP", function(value)
        if not value then stopXP() end
    end)
    main:CreateText({text = "Earns XP while you move. Briefly visits your bench to start, then brings you back. With Auto throw on, trains between throws."})
    local throwStatus = main:CreateText({text = "Auto throw: off"})
    local xpStatus = main:CreateText({text = "Auto XP: off"})
    local buyStatus = main:CreateText({text = "Upgrades: off"})
    local rewardStatus = main:CreateText({text = "Rewards: off"})
    local rewardAttempts, lastReward, nextRewards = 0, "none", 0
    local rewardCooldown = {}
    local groupEligible
    task.spawn(function()
        if game.CreatorType == Enum.CreatorType.Group then
            local ok, belongs = pcall(function() return player:IsInGroup(game.CreatorId) end)
            if ok then groupEligible = belongs end
        end
    end)
    local function claimReward(key, action, ...)
        local now = os.clock()
        if now < (rewardCooldown[key] or 0) then return end
        rewardCooldown[key] = now + 15
        rewardAttempts += 1
        lastReward = key
        remote:FireServer(action, ...)
    end
    local function claimRewards(now)
        if not cfg.autoRewards or now < nextRewards then return end
        nextRewards = now + 3
        local data = State.data
        if not data or Config.teaching(data) then return end
        local serverNow = workspace:GetServerTimeNow()
        local _, dailyReady = Daily.state(data, serverNow, Daily.tzOf(data, 0))
        if dailyReady then claimReward("daily", "daily") end
        local quests = data.DailyQuest
        if type(quests) == "table" and quests.V == Quests.V and type(quests.Ids) == "table" then
            for i, id in quests.Ids do
                if Quests.canClaim(quests, i) then
                    claimReward("quest " .. tostring(quests.On) .. "/" .. i, "dailyQuest", {cmd = "claim", i = i, on = quests.On, id = id})
                end
            end
        end
        if Config.indexWaiting(data) > 0 then claimReward("pet index", "indexClaim", "all") end
        local adventNow = Advent.now()
        local tz = Advent.tzOf(data, 0)
        local today = Advent.today(adventNow, tz)
        if today and Advent.state(data, today, adventNow, tz) == "ready" then
            claimReward("advent " .. today, "advent")
        end
        local giftStart = player:GetAttribute("GiftT0")
        if PlayGifts.ON and type(giftStart) == "number" then
            local ready = PlayGifts.ready(math.max(0, serverNow - giftStart), player:GetAttribute("GiftGot") or 0)
            if #ready > 0 then claimReward("playtime gifts", "playGift", "all") end
        end
        for i in Presents.TRACK do
            if Presents.claimable(data, i, serverNow) then claimReward("Christmas reward " .. i, "xmasClaim", i) end
        end
        if (tonumber(data.Offline) or 0) > 0 then claimReward("offline income", "offline", "claim") end
        if groupEligible and data.GroupGift == false then claimReward("group gift", "gift", true) end
        if Forever.claimable(data.Forever, serverNow) then claimReward("free reward track", "forever", "claim") end
    end

    local function finishRun()
        if not session then return end
        if session.phase == "flight" then completed += 1 end
        session = nil
        -- Give training several ticks between throws when both controls are enabled.
        nextThrow = os.clock() + (cfg.walkingXP and 4 or 0.8)
        nextXP = os.clock() + 0.25
        nextPlace = math.min(nextPlace, os.clock() + 0.5)
    end
    table.insert(connections, remotes.Fx.OnClientEvent:Connect(function(action, userId, payload)
        if not active or userId ~= player.UserId or not session then return end
        if action == "start" and session.phase == "starting" then
            session.phase = "meter"
            -- The server starts its clock on the request, before acknowledgement arrives.
            local peak = Config.meterHalf()
            local period = peak * 2
            local earliest = math.max(Config.Toss.METER.DEAD, os.clock() - session.requestedAt + 0.05)
            while peak < earliest do peak += period end
            session.peak = peak
            session.deadline = os.clock() + peak + 6
        elseif action == "toss" then
            session.phase = "flight"
            session.deadline = os.clock() + 180
        elseif action == "end" then
            if payload ~= "cashout" then lastError = tostring(payload) end
            finishRun()
        end
    end))
    table.insert(connections, remotes.Note.OnClientEvent:Connect(function(action, payload)
        if not active then return end
        if action == "runEnd" then finishRun()
        elseif action == "tossed" and session and type(payload) == "table" then
            session.phase = "flight"
            session.deadline = os.clock() + math.max(90, (tonumber(payload.flight) or 0) + 60)
            lastRating = tostring(payload.rating or "?")
            if payload.top == true or payload.rating == 1 then perfect += 1 end
        elseif action == "placed" or action == "placedItem" then
            nextPlace = math.min(nextPlace, os.clock() + 0.5)
        end
    end))
    table.insert(connections, player.CharacterAdded:Connect(function()
        stopXP()
        cancelThrow()
        nextThrow = os.clock() + 3
        nextXP = os.clock() + 3
    end))

    local function beginXP(root, humanoid, now)
        if player:GetAttribute("Benching") then return end -- Leave manual training to the player.
        local plots = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Plots")
        local plot = plots and plots:FindFirstChild("Plot" .. tostring(player:GetAttribute("Plot") or (State.data and State.data.Plot)))
        local curl = plot and plot:FindFirstChild("Curl")
        local base = curl and curl:FindFirstChild("Base")
        if not base then nextXP = now + 3; return end
        xp = {phase = "starting", root = root, returnCF = root.CFrame,
            deadline = now + 3, strength = player:GetAttribute("Strength") or 0,
            progressAt = now, rotate = humanoid.AutoRotate}
        nextXP = now + 5
        local offset = root.Position - base.Position
        if Vector2.new(offset.X, offset.Z).Magnitude > (curl:GetAttribute("Radius") or 6) then
            xp.phase = "approaching"
            xp.relocated = true
            xp.sendAt = now + 0.2
            root.CFrame = CFrame.new(base.Position + Vector3.new(0, 3, 0)) * root.CFrame.Rotation
        else
            remote:FireServer("bench", true)
        end
    end
    local function updateXP(root, humanoid, now)
        if not cfg.walkingXP or session or State.tossing() then
            stopXP()
            return
        end
        if not xp then
            if now >= nextXP and not (cfg.autoThrow and now >= nextThrow) then beginXP(root, humanoid, now) end
            return
        end
        if root ~= xp.root then stopXP(); return end
        if xp.phase == "approaching" then
            if now >= xp.sendAt then
                xp.phase = "starting"
                xp.deadline = now + 3
                remote:FireServer("bench", true)
            end
        elseif xp.phase == "starting" then
            if player:GetAttribute("Benching") then
                root.Anchored = false
                root.CFrame = xp.returnCF
                humanoid.AutoRotate = xp.rotate
                -- This is a local attribute change; the server's training session stays active.
                player:SetAttribute("Benching", false)
                xp.phase = "training"
                xp.progressAt = now
            elseif now >= xp.deadline then
                if xp.relocated then root.CFrame = xp.returnCF end
                stopXP()
                lastError = "Training start was not accepted"
            elseif not xp.relocated and not root.Anchored then
                -- Follow movement during the request instead of snapping to an older position.
                xp.returnCF = root.CFrame
            end
        else
            root.Anchored = false
            if player:GetAttribute("Benching") then player:SetAttribute("Benching", false) end
            local strength = player:GetAttribute("Strength") or 0
            if strength > xp.strength then xp.strength = strength; xp.progressAt = now end
            if now - xp.progressAt > 6 then stopXP(); nextXP = now + 2 end
        end
    end
    local function buyUpgrades(now)
        if now < nextBuy then return end
        nextBuy = now + 2
        local data = State.data
        if not data then return end
        local cash = tonumber(data.Cash) or 0
        if cfg.autoBench then
            local tier = Config.benchTier(data)
            local bench = Config.nextBar(tier, data)
            local locked = bench and Config.barLocked(data, tier + 1)
            lastBench = not bench and "max" or locked and "level locked" or "saving"
            if bench and not locked and cash >= bench.cost then
                remote:FireServer("upgrade", "Bench")
                lastBench = "buying " .. bench.name
                return -- Re-read replicated balance before a trail purchase.
            end
        end
        if cfg.autoTrail then
            local best = Trails.best(data)
            if best and data.Trail ~= best.id then
                remote:FireServer("trail", {id = best.id})
                lastTrail = "equipping " .. best.name
                return
            end
            local trail = Trails.nextToBuy(data, data)
            lastTrail = "saving / best available"
            if trail and trail.cost > 0 and cash >= trail.cost then
                remote:FireServer("trail", {id = trail.id})
                lastTrail = "buying " .. trail.name
            end
        end
    end
    local lastStatus = 0
    local function step(dt)
        if not active or not hub.alive then return end
        local now = os.clock()
        frame += (math.clamp(dt, 0.001, 0.25) - frame) * 0.1
        local root, humanoid = characterParts()
        if not root then stopXP(); cancelThrow(); return end
        updateXP(root, humanoid, now)
        if cfg.autoThrow and not session and now >= nextThrow and not State.tossing()
            and not player:GetAttribute("Tossing") and not player:GetAttribute("Benching")
            and not (State.hatching or State.buying or State.menuOpen) then
            -- Never enter Toss.start: that path locks the camera and applies throw poses.
            stopXP()
            session = {phase = "starting", requestedAt = now, deadline = now + 5}
            remote:FireServer("start", root.CFrame)
        end
        if session then
            -- The server anchors the root when accepting a throw, even without the client UI.
            root.Anchored = false
            if session.phase == "meter" and now - session.requestedAt >= session.peak then
                remote:FireServer("throw", {t = session.peak, frame = frame, lucky = false, oc = false})
                session.phase = "flight"
                session.deadline = now + 180
            elseif now > session.deadline then
                lastError = "Throw timed out; retrying"
                cancelThrow()
            end
        end
        if cfg.autoPlace and now >= nextPlace then
            nextPlace = now + 5
            local signature = petSignature()
            if signature and signature ~= placedSignature then
                placedSignature = signature
                remote:FireServer("equipBest")
            end
        end
        if (cfg.autoBench or cfg.autoTrail or cfg.autoRewards) and now >= nextCollect then
            nextCollect = now + 5
            remote:FireServer("collectAll")
        end
        buyUpgrades(now)
        claimRewards(now)
        if now - lastStatus >= 1 then
            lastStatus = now
            local throwLabels = {starting = "starting", meter = "timing throw", flight = "egg in flight"}
            local xpLabels = {approaching = "starting at bench", starting = "starting", training = "earning XP"}
            throwStatus:Set(string.format("Auto throw: %s | Throws: %d | Perfect: %d",
                session and throwLabels[session.phase] or cfg.autoThrow and "waiting" or "off", completed, perfect))
            xpStatus:Set(string.format("Auto XP: %s | Session XP: %.2f",
                not cfg.walkingXP and "off" or session and "waiting for throw to finish" or xp and xpLabels[xp.phase] or "waiting",
                (player:GetAttribute("Strength") or initialStrength) - initialStrength))
            buyStatus:Set("Bench: " .. (cfg.autoBench and lastBench or "off") .. " | Trail: " .. (cfg.autoTrail and lastTrail or "off")
                .. (lastError ~= "" and (" | " .. lastError) or ""))
            rewardStatus:Set(not cfg.autoRewards and "Rewards: off" or ("Rewards: checking | Last request: " .. lastReward))
        end
    end
    table.insert(connections, RunService.Heartbeat:Connect(function(dt)
        local ok, err = pcall(step, dt)
        if not ok then
            lastError = tostring(err)
            if os.clock() - lastStatus >= 1 then lastStatus = os.clock(); warn("Saase egg automation:", err) end
        end
    end))
    local previousCleanup = hub.cleanupStuff
    hub.cleanupStuff = function()
        active = false
        if Hud.toast == filteredToast then Hud.toast = originalToast end
        for _, connection in connections do connection:Disconnect() end
        stopXP()
        cancelThrow()
        if previousCleanup then previousCleanup() end
    end
    main:Select()
end

