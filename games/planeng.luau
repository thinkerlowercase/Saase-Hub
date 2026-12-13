-- PlaneNG collectible highlights, using the client's live sky target state.
return function(hub)
    local HttpService = game:GetService("HttpService")
    local cfg = {balloons = true, presents = true, labels = true}
    local path = "Saase hub/" .. tostring(game.GameId) .. ".planeng.json"
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        for key, default in cfg do
            if type(saved[key]) == type(default) then cfg[key] = saved[key] end
        end
    end)
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode(cfg)) end)
    end
    local tab = hub:CreateFunctionTab("Main", "gift")
    local index = table.find(hub.functionChildren, tab)
    if index then table.remove(hub.functionChildren, index) end
    table.insert(hub.functionChildren, 1, tab)
    for order, child in hub.functionChildren do child.topbarItem.LayoutOrder = 19 + order end
    local function toggle(name, key)
        tab:CreateToggle({name = name, value = cfg[key], callback = function(value)
            cfg[key] = value
            save()
            hub:Update()
        end})
    end
    toggle("Balloon highlights", "balloons")
    toggle("Present highlights", "presents")
    toggle("Collectible names and distance", "labels")
    local status = tab:CreateText({text = "Collectibles: waiting for the game"})
    local sky
    task.spawn(function()
        while hub.alive and not sky do
            local root = game:GetService("ReplicatedStorage"):FindFirstChild("PlaneNG")
            local client = root and root:FindFirstChild("Client")
            local module = client and client:FindFirstChild("SkyTargets")
            if module then
                local ok, result = pcall(require, module)
                if ok and type(result) == "table" and type(result._items) == "table" then sky = result end
            end
            if not sky then task.wait(3) end
        end
    end)
    local lastStatus
    hub.updateGame = function(self, seen)
        local balloons, presents = 0, 0
        if sky then
            local camera = workspace.CurrentCamera
            for _, item in sky._items do
                local kind = item.row and item.row.kind
                local balloon = kind == "Balloon"
                local present = kind == "Present" or kind == "GiantPresent"
                local model, part = item.model, item.rootPart
                -- Collected targets briefly remain visible as falling wreckage.
                -- Only mark live models currently rendered by the game.
                if (balloon or present) and item.alive and not (item.off or item.fall or item.gone or item.hidden)
                    and model and model:IsDescendantOf(workspace) and part and part:IsDescendantOf(model) then
                    if balloon then balloons += 1 else presents += 1 end
                    local enabled = balloon and cfg.balloons or present and cfg.presents
                    if enabled then
                        local name = balloon and "Balloon" or kind == "GiantPresent" and "Giant present" or "Present"
                        local distance = camera and (camera.CFrame.Position - part.Position).Magnitude
                        local text = name .. (distance and ("\n" .. math.floor(distance / 3.2 + 0.5) .. " m") or "")
                        self:Mark(model, part, text,
                            balloon and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(100, 255, 150),
                            true, cfg.labels, seen)
                    end
                end
            end
        end
        local message = sky and ("Active collectibles: " .. balloons .. " balloons / " .. presents .. " presents")
            or "Collectibles: waiting for the game"
        if message ~= lastStatus then lastStatus = message; status:Set(message) end
    end
    hub.planeng = {config = cfg}
    save()
    hub:Update()
    tab:Select()
end
