-- Murder Mystery 2 | Universe ID: 66654135 | Place ID: 142823291
-- Shared UI is created by loader.luau and passed into this module.
return function(hub)
    local Players = game:GetService("Players")
    local cfg = {murderer = true, sheriff = true, innocent = true, gun = true, coins = false,
        gunNames = true, coinNames = true, murdererNames = true, sheriffNames = true,
        innocentNames = true, antiFling = false, defaultsVersion = 2}
    local path = "Saase hub/66654135.highlights.json"
    pcall(function()
        local saved = game:GetService("HttpService"):JSONDecode(readfile(path))
        for key in cfg do if type(saved[key]) == "boolean" then cfg[key] = saved[key] end end
        if saved.defaultsVersion ~= 2 then cfg.coins = false end
    end)
    local function save()
        pcall(function() writefile(path, game:GetService("HttpService"):JSONEncode(cfg)) end)
    end
    local tab = hub:CreateFunctionTab("Highlights", "eye")
    local esp = hub:CreateFunctionTab("ESP", "tag")
    tab:CreateText({text = "Red: murderer | Blue: sheriff / gun holder | Green: innocent"})
    for _, item in {{"Murderer highlight", "murderer"}, {"Sheriff highlight", "sheriff"},
        {"Innocent highlight", "innocent"}, {"Gun highlight", "gun"},
        {"Coin highlight", "coins"}} do
        local key = item[2]
        tab:CreateToggle({name = item[1], value = cfg[key], callback = function(value)
            cfg[key] = value; save(); hub:Update()
        end})
    end
    for _, item in {{"Murderer name ESP", "murdererNames"}, {"Sheriff name ESP", "sheriffNames"},
        {"Innocent name ESP", "innocentNames"}, {"Gun name ESP", "gunNames"}, {"Coin name ESP", "coinNames"}} do
        local key = item[2]
        esp:CreateToggle({name = item[1], value = cfg[key], callback = function(value)
            cfg[key] = value; save(); hub:Update()
        end})
    end
    local misc = hub:CreateFunctionTab("Misc", "settings")
    local collisionFolder = Instance.new("Folder")
    collisionFolder.Name = "MM2PlayerNoCollision"
    collisionFolder.Parent = workspace
    local collisionPairs = {}
    local function clearCollisions()
        collisionFolder:ClearAllChildren()
        table.clear(collisionPairs)
    end
    misc:CreateToggle({name = "Anti fling", value = cfg.antiFling, callback = function(value)
        cfg.antiFling = value
        if not value then clearCollisions() end
        save()
    end})
    -- Pair only local and remote character parts; world collision stays intact.
    local function updateCollisions()
        if not cfg.antiFling then return end
        local character = Players.LocalPlayer.Character
        local localParts, remoteParts, active = {}, {}, {}
        if character then
            for _, part in character:GetDescendants() do
                if part:IsA("BasePart") then table.insert(localParts, part); active[part] = true end
            end
        end
        for _, player in Players:GetPlayers() do
            if player ~= Players.LocalPlayer and player.Character then
                for _, part in player.Character:GetDescendants() do
                    if part:IsA("BasePart") then table.insert(remoteParts, part); active[part] = true end
                end
            end
        end
        for localPart, pairs in collisionPairs do
            for remotePart, constraint in pairs do
                if not active[localPart] or not active[remotePart] then constraint:Destroy(); pairs[remotePart] = nil end
            end
            if not active[localPart] then collisionPairs[localPart] = nil end
        end
        for _, localPart in localParts do
            local pairs = collisionPairs[localPart] or {}
            collisionPairs[localPart] = pairs
            for _, remotePart in remoteParts do
                if not pairs[remotePart] then
                    local constraint = Instance.new("NoCollisionConstraint")
                    constraint.Part0 = localPart
                    constraint.Part1 = remotePart
                    constraint.Parent = collisionFolder
                    pairs[remotePart] = constraint
                end
            end
        end
    end
    local destroy = hub.Destroy
    hub.Destroy = function(self)
        collisionFolder:Destroy()
        destroy(self)
    end
    tab:Select()
    -- Reuse base player marks, font, distance and inventory; role names use usernames.
    local colors = {Murderer = Color3.fromRGB(255, 55, 55), Sheriff = Color3.fromRGB(45, 125, 255),
        Hero = Color3.fromRGB(45, 125, 255), Innocent = Color3.fromRGB(65, 235, 100)}
    local keys = {Murderer = "murderer", Sheriff = "sheriff", Hero = "sheriff", Innocent = "innocent"}
    local roles, lastRoles = {}, 0
    local roundActive, roundEpoch = false, 0
    for _, player in Players:GetPlayers() do
        if player:GetAttribute("Alive") == true then roundActive = true; break end
    end
    local gameplay = game.ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Gameplay")
    local function setRound(active)
        roundEpoch += 1
        roundActive = active
        roles, lastRoles = {}, 0
        hub:Update()
    end
    for _, name in {"GameOver", "RoundEndFade"} do
        local event = gameplay:FindFirstChild(name)
        if event and event:IsA("RemoteEvent") then
            hub:Connect(event.OnClientEvent, function() setRound(false) end)
        end
    end
    local start = gameplay:FindFirstChild("RoundStart")
    if start and start:IsA("RemoteEvent") then
        hub:Connect(start.OnClientEvent, function() setRound(true) end)
    end
    local tracked, coinMarks, coinLabels = {}, {}, {}
    local folder = Instance.new("Folder")
    folder.Name = "MM2CoinHighlights"
    folder.Parent = hub.gui
    local function track(object)
        if object.Name == "GunDrop" and (object:IsA("BasePart") or object:IsA("Model")) then
            tracked[object] = "gun"
        elseif object.Name == "MainCoin" and object:IsA("BasePart") and object:FindFirstAncestor("CoinContainer") then
            tracked[object] = "coin"
        end
    end
    for _, object in workspace:GetDescendants() do track(object) end
    hub:Connect(workspace.DescendantAdded, track)
    hub:Connect(workspace.DescendantRemoving, function(object)
        tracked[object] = nil
        if coinMarks[object] then coinMarks[object]:Destroy(); coinMarks[object] = nil end
        if coinLabels[object] then coinLabels[object]:Destroy(); coinLabels[object] = nil end
    end)
    task.spawn(function()
        while hub.alive do
            local remotes = game.ReplicatedStorage:FindFirstChild("Remotes")
            local gameplay = remotes and remotes:FindFirstChild("Gameplay")
            local remote = gameplay and gameplay:FindFirstChild("GetCurrentPlayerData")
            if roundActive and remote and remote:IsA("RemoteFunction") then
                local epoch = roundEpoch
                local ok, data = pcall(function() return remote:InvokeServer() end)
                if not hub.alive then return end
                if ok and type(data) == "table" and roundActive and epoch == roundEpoch then
                    roles = data; lastRoles = os.clock()
                end
            end
            task.wait(1)
        end
    end)
    hub.mm2 = {config = cfg, coinMarks = coinMarks, coinLabels = coinLabels, tracked = tracked,
        collisionFolder = collisionFolder, clearCollisions = clearCollisions}
    hub.customPlayerESP = true
    hub.updateGame = function(self, seen)
        updateCollisions()
        local counts = {Murderer = 0, Sheriff = 0, Innocent = 0, gun = 0, coins = 0}
        for _, player in Players:GetPlayers() do
            local character = player.Character
            local part = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            if player ~= Players.LocalPlayer and part then
                local data = roundActive and player:GetAttribute("Alive") == true
                    and os.clock() - lastRoles < 4 and roles[player.Name]
                local humanoid = character:FindFirstChildOfClass("Humanoid")
                local role = data and not data.Dead and not data.Killed and humanoid and humanoid.Health > 0 and data.Role
                local key = role and keys[role]
                local enabled = key and cfg[key] == true or false
                local roleName = key and cfg[key .. "Names"] == true or false
                local lines = {}
                if roleName then table.insert(lines, player.Name)
                elseif self.options.names then table.insert(lines, self:Name(player)) end
                if self.options.inventory then table.insert(lines, self:Inventory(player)) end
                self:Mark(character, part, table.concat(lines, "\n"), colors[role] or Color3.fromRGB(180, 180, 180),
                    enabled, roleName or self.options.names or self.options.inventory, seen)
                if enabled then
                    self.marks[character].highlight.FillTransparency = 0.4
                    counts[role == "Hero" and "Sheriff" or role] += 1
                end
            end
        end
        local camera = workspace.CurrentCamera
        for object, kind in tracked do
            if not object:IsDescendantOf(workspace) then continue end
            if kind == "gun" and (cfg.gun or cfg.gunNames) then
                local part = object:IsA("BasePart") and object or object:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    self:Mark(object, part, "Gun", Color3.fromRGB(255, 200, 40), cfg.gun, cfg.gunNames, seen)
                    counts.gun += 1
                end
            elseif kind == "coin" then
                local label = coinLabels[object]
                if cfg.coinNames and not label then
                    label = Instance.new("BillboardGui")
                    label.Name = "CoinNameESP"
                    label.Adornee = object
                    label.AlwaysOnTop = true
                    label.Size = UDim2.fromOffset(80, 24)
                    label.StudsOffsetWorldSpace = Vector3.new(0, 1, 0)
                    local text = Instance.new("TextLabel")
                    text.Size = UDim2.fromScale(1, 1)
                    text.BackgroundTransparency = 1
                    text.Text = "Coin"
                    text.TextSize = 14
                    text.TextColor3 = Color3.fromRGB(255, 210, 35)
                    text.TextStrokeTransparency = 0.2
                    text.Parent = label
                    label.Parent = folder
                    coinLabels[object] = label
                end
                if label then
                    label.Enabled = cfg.coinNames and object.Transparency < 1
                    label.MaxDistance = self.options.distance
                    label.TextLabel.Font = Enum.Font[self.options.font] or Enum.Font.Gotham
                end
                local visible = cfg.coins and object.Transparency < 1 and camera
                    and (camera.CFrame.Position - object.Position).Magnitude <= self.options.distance
                local mark = coinMarks[object]
                if visible and not mark then
                    -- Adornments avoid the simultaneous Highlight limit for many coins.
                    mark = Instance.new("SphereHandleAdornment")
                    mark.Name = "CoinHighlight"
                    mark.Adornee = object
                    mark.Radius = 0.65
                    mark.Color3 = Color3.fromRGB(255, 210, 35)
                    mark.Transparency = 0.25
                    mark.AlwaysOnTop = true
                    mark.ZIndex = 5
                    mark.Parent = folder
                    coinMarks[object] = mark
                end
                if mark then mark.Visible = visible == true end
                if visible then counts.coins += 1 end
            end
        end
        self.mm2.counts = counts
    end
    hub:Update()
    save()
    local main = loadstring(game:HttpGet("https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/games/mm2-main.luau?v=" .. game:GetService("HttpService"):GenerateGUID(false)))()
    main(hub, {
        active = function() return roundActive end,
        role = function(player)
            if not roundActive or player:GetAttribute("Alive") ~= true or os.clock()-lastRoles >= 4 then return nil end
            local data = roles[player.Name]
            return data and not data.Dead and not data.Killed and data.Role or nil
        end,
    })
    tab:Select()
end