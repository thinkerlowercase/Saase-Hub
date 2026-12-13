-- Murder Mystery 2 | Universe ID: 66654135 | Place ID: 142823291
-- Shared UI is created by loader.luau and passed into this module.
return function(hub)
    local Players = game:GetService("Players")
    local cfg = {murderer = true, sheriff = true, innocent = true, gun = true, coins = true}
    local path = "Saase hub/66654135.highlights.json"
    pcall(function()
        local saved = game:GetService("HttpService"):JSONDecode(readfile(path))
        for key in cfg do if type(saved[key]) == "boolean" then cfg[key] = saved[key] end end
    end)
    local function save()
        pcall(function() writefile(path, game:GetService("HttpService"):JSONEncode(cfg)) end)
    end
    local tab = hub:CreateFunctionTab("MM2 highlights", "eye")
    tab:CreateText({text = "Red: murderer | Blue: sheriff / gun holder | Green: innocent"})
    for _, item in {{"Murderer highlight", "murderer"}, {"Sheriff highlight", "sheriff"},
        {"Innocent highlight", "innocent"}, {"Dropped sheriff gun highlight", "gun"},
        {"Coins through walls", "coins"}} do
        local key = item[2]
        tab:CreateToggle({name = item[1], value = cfg[key], callback = function(value)
            cfg[key] = value; save(); hub:Update()
        end})
    end
    -- Colors carry roles; shared name/inventory controls stay independent.
    local colors = {Murderer = Color3.fromRGB(255, 55, 55), Sheriff = Color3.fromRGB(45, 125, 255),
        Hero = Color3.fromRGB(45, 125, 255), Innocent = Color3.fromRGB(65, 235, 100)}
    local keys = {Murderer = "murderer", Sheriff = "sheriff", Hero = "sheriff", Innocent = "innocent"}
    local roles, lastRoles = {}, 0
    local tracked, coinMarks = {}, {}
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
    end)
    task.spawn(function()
        while hub.alive do
            local remotes = game.ReplicatedStorage:FindFirstChild("Remotes")
            local gameplay = remotes and remotes:FindFirstChild("Gameplay")
            local remote = gameplay and gameplay:FindFirstChild("GetCurrentPlayerData")
            if remote and remote:IsA("RemoteFunction") then
                local ok, data = pcall(function() return remote:InvokeServer() end)
                if not hub.alive then return end
                if ok and type(data) == "table" then roles = data; lastRoles = os.clock() end
            end
            task.wait(1)
        end
    end)
    hub.mm2 = {config = cfg, coinMarks = coinMarks, tracked = tracked}
    hub.updateGame = function(self, seen)
        local counts = {Murderer = 0, Sheriff = 0, Innocent = 0, gun = 0, coins = 0}
        for _, player in Players:GetPlayers() do
            local character = player.Character
            local part = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            if player ~= Players.LocalPlayer and part then
                local data = os.clock() - lastRoles < 4 and roles[player.Name]
                local humanoid = character:FindFirstChildOfClass("Humanoid")
                local role = data and not data.Dead and not data.Killed and humanoid and humanoid.Health > 0 and data.Role
                local key = role and keys[role]
                local enabled = key and cfg[key] == true or false
                local lines = {}
                if self.options.names then table.insert(lines, self:Name(player)) end
                if self.options.inventory then table.insert(lines, self:Inventory(player)) end
                self:Mark(character, part, table.concat(lines, "\n"), colors[role] or Color3.fromRGB(180, 180, 180),
                    enabled, self.options.names or self.options.inventory, seen)
                if enabled then
                    self.marks[character].highlight.FillTransparency = 0.4
                    counts[role == "Hero" and "Sheriff" or role] += 1
                end
            end
        end
        local camera = workspace.CurrentCamera
        for object, kind in tracked do
            if not object:IsDescendantOf(workspace) then continue end
            if kind == "gun" and cfg.gun then
                local part = object:IsA("BasePart") and object or object:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    self:Mark(object, part, "", Color3.fromRGB(255, 200, 40), true, false, seen)
                    counts.gun += 1
                end
            elseif kind == "coin" then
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
end