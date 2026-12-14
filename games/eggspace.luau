-- Throw An Egg Into Space
return function(hub)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local HttpService = game:GetService("HttpService")
    local player = Players.LocalPlayer
    local remote = game.ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Act")
    local cfg = {autoPlace = false, walkingXP = false}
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
    main:CreateToggle({name = "Auto place best pets", value = cfg.autoPlace, callback = function(value)
        cfg.autoPlace = value; save()
    end})
    main:CreateButton({name = "Place best pets now", callback = function()
        remote:FireServer("equipBest")
    end})
    local ownedSession = false
    local function stopXP()
        if ownedSession then
            remote:FireServer("bench", false)
            ownedSession = false
        end
    end
    main:CreateToggle({name = "Gain XP while walking", value = cfg.walkingXP, callback = function(value)
        cfg.walkingXP = value; save()
        if not value then stopXP() end
    end})
    main:CreateText({text = "Walking XP uses the game's training session while releasing movement. Start near your barbell; the server controls XP and range."})
    local status = main:CreateText({text = "Walking XP: off"})
    local lastStart, lastPlace, lastStatus = -math.huge, -math.huge, 0
    local baseline = player:GetAttribute("Strength") or 0
    local connection = RunService.Heartbeat:Connect(function()
        if not hub.alive then return end
        local now = os.clock()
        if cfg.autoPlace and now - lastPlace >= 3 then
            lastPlace = now
            remote:FireServer("equipBest")
        end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if cfg.walkingXP and root and humanoid and humanoid.Health > 0 then
            if not player:GetAttribute("Benching") and now - lastStart >= 3 then
                lastStart = now
                ownedSession = true
                remote:FireServer("bench", true)
            end
            if ownedSession and player:GetAttribute("Benching") then root.Anchored = false end
        end
        if now - lastStatus >= 1 then
            lastStatus = now
            local gain = (player:GetAttribute("Strength") or baseline) - baseline
            local mode = not cfg.walkingXP and "off" or (player:GetAttribute("Benching") and "training" or "move near your barbell")
            status:Set({text = string.format("Walking XP: %s | XP gained: %.2f", mode, gain)})
        end
    end)
    local previousCleanup = hub.cleanupStuff
    hub.cleanupStuff = function()
        connection:Disconnect()
        stopXP()
        if previousCleanup then previousCleanup() end
    end
    main:Select()
end

