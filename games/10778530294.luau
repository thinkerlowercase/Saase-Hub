-- FPV Simulator: universe 10778530294.
return function(ui)
    local Players = game:GetService("Players")
    local tab = ui:CreateFunctionTab("Drone stuff", "crosshair")
    tab:CreateToggle({name = "Drone highlights", value = ui.options.drones,
        callback = function(v) ui.options.drones = v end})
    ui.updateGame = function(self, seen)
        if not self.options.drones then return end
        local folder = workspace:FindFirstChild("RemoteDrones")
        if not folder then return end
        for _, drone in folder:GetChildren() do
            if drone:IsA("Model") then
                local ownerName = drone.Name:match("^Drone_(.+)$")
                local owner = ownerName and Players:FindFirstChild(ownerName)
                if owner ~= Players.LocalPlayer then
                    local part = drone:FindFirstChild("Root") or drone.PrimaryPart or drone:FindFirstChildWhichIsA("BasePart", true)
                    if part then
                        self:Mark(drone, part, "", Color3.fromRGB(255, 170, 60), true, false, seen)
                    end
                end
            end
        end
    end

    -- FPV-only firearm aiming. No shared base changes.
    local localPlayer = Players.LocalPlayer
    local gunConfig = require(game.ReplicatedStorage.GunKit.GunConfig)
    local fireRemote = game.ReplicatedStorage.GunNet.Fire
    local gunScript = localPlayer.PlayerScripts:FindFirstChild("GunClient")
    local cfg = {enabled = false, radius = 150, color = {255, 255, 255}, closest = false}
    local configPath = "Saase hub/" .. tostring(game.GameId) .. ".firearms.json"
    pcall(function()
        if isfile(configPath) then
            local saved = game:GetService("HttpService"):JSONDecode(readfile(configPath))
            if type(saved.enabled) == "boolean" then cfg.enabled = saved.enabled end
            if type(saved.closest) == "boolean" then cfg.closest = saved.closest end
            if type(saved.radius) == "number" then cfg.radius = math.clamp(saved.radius, 25, 600) end
            if type(saved.color) == "table" and #saved.color == 3 then
                local valid = true
                for _, v in saved.color do if type(v) ~= "number" or v < 0 or v > 255 then valid = false end end
                if valid then cfg.color = saved.color end
            end
        end
    end)
    local function saveAim()
        pcall(function() writefile(configPath, game:GetService("HttpService"):JSONEncode(cfg)) end)
    end
    local aimTab = ui:CreateFunctionTab("Firearms", "crosshair")
    local status = aimTab:CreateText({text = "Silent aim: initializing"})
    local aimGui = Instance.new("ScreenGui")
    aimGui.Name = "SaaseFPVAimCircle"
    aimGui.IgnoreGuiInset = true
    aimGui.ScreenInsets = Enum.ScreenInsets.None
    aimGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
    aimGui.ClipToDeviceSafeArea = false
    aimGui.ResetOnSpawn = false
    aimGui.Parent = localPlayer:WaitForChild("PlayerGui")
    local circle = Instance.new("Frame")
    circle.BackgroundTransparency = 1
    circle.AnchorPoint = Vector2.new(0.5, 0.5)
    circle.Visible = false
    circle.Parent = aimGui
    local round = Instance.new("UICorner")
    round.CornerRadius = UDim.new(1, 0)
    round.Parent = circle
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.5
    stroke.Parent = circle
    local function color() return Color3.fromRGB(cfg.color[1], cfg.color[2], cfg.color[3]) end
    aimTab:CreateToggle({name = "Silent aim (firearms only)", value = cfg.enabled,
        callback = function(v) cfg.enabled = v; saveAim() end})
    aimTab:CreateToggle({name = "Target closest (ppl + drone)", value = cfg.closest,
        callback = function(v) cfg.closest = v; saveAim() end})
    aimTab:CreateSlider({name = "Circle radius", range = {25, 600}, increment = 5, value = cfg.radius,
        suffix = " px", callback = function(v) cfg.radius = v; saveAim() end})
    aimTab:CreateColorPicker({name = "Circle color", color = color(), callback = function(v)
        cfg.color = {math.floor(v.R*255+0.5), math.floor(v.G*255+0.5), math.floor(v.B*255+0.5)}
        saveAim()
    end})
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local target, equipped, weapon
    local function heldFirearm()
        if localPlayer:GetAttribute("DroneFlying") == true then return nil end
        local camera = workspace.CurrentCamera
        local character = localPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = humanoid and humanoid.RootPart
        local hud = localPlayer.PlayerGui:FindFirstChild("GunHud")
        if not camera or camera.CameraType == Enum.CameraType.Scriptable or not humanoid or humanoid.Health <= 0
            or not root or root.Anchored or not hud or not hud.Enabled then return nil end
        local tool, settings = gunConfig.held(localPlayer.Character)
        if tool and tool:IsA("Tool") and tool:GetAttribute("Gun") and settings then return tool, settings end
    end
    local function chooseTarget(origin)
        local camera = workspace.CurrentCamera
        if not camera or not equipped or not weapon then return nil end
        local center = camera.ViewportSize / 2
        local best, distance = nil, math.huge
        rayParams.FilterDescendantsInstances = {localPlayer.Character, camera}
        for _, other in Players:GetPlayers() do
            local character = other.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local head = character and character:FindFirstChild("Head")
            if other ~= localPlayer and humanoid and humanoid.Health > 0 and head and not character:FindFirstChildOfClass("ForceField") then
                local point, onScreen = camera:WorldToViewportPoint(head.Position)
                local d = (Vector2.new(point.X, point.Y) - center).Magnitude
                -- Closest means closest to the viewing direction; never world distance.
                -- With closest mode off, keep the current valid target inside the circle.
                local score = not cfg.closest and head == target and -1 or d
                if onScreen and d <= cfg.radius and score < distance and (head.Position-origin).Magnitude <= (weapon.Range or 2000) then
                    local hit = workspace:Raycast(origin, head.Position-origin, rayParams)
                    if not hit or hit.Instance:IsDescendantOf(character) then best, distance = head, score end
                end
            end
        end
        local drones = workspace:FindFirstChild("RemoteDrones")
        if drones then
            for _, drone in drones:GetChildren() do
                if drone:IsA("Model") and drone.Name ~= "Drone_" .. localPlayer.Name then
                    local part = drone:FindFirstChild("Frame") or drone:FindFirstChild("Root") or drone.PrimaryPart
                    if part and part:IsA("BasePart") then
                        local point, onScreen = camera:WorldToViewportPoint(part.Position)
                        local d = (Vector2.new(point.X, point.Y)-center).Magnitude
                        local score = not cfg.closest and part == target and -1 or d
                        if onScreen and d <= cfg.radius and score < distance and (part.Position-origin).Magnitude <= (weapon.Range or 2000) then
                            local hit = workspace:Raycast(origin, part.Position-origin, rayParams)
                            if not hit or hit.Instance:IsDescendantOf(drone) then best, distance = part, score end
                        end
                    end
                end
            end
        end
        target = best
        return best
    end
    local getUps = getupvalues or (debug and debug.getupvalues)
    local setUp = setupvalue or (debug and debug.setupvalue)
    local attached, hookError
    local metrics = {shots = 0, redirected = 0, errors = 0, reason = "Waiting for a shot"}
    local function redirectArgs(args)
        equipped, weapon = heldFirearm()
        if not ui.alive or not cfg.enabled or not equipped or typeof(args[1]) ~= "Vector3" or typeof(args[2]) ~= "Vector3" then
            metrics.reason = not cfg.enabled and "Disabled" or not equipped and "No active firearm" or "Invalid shot arguments"
            return args
        end
        local selected = chooseTarget(args[1])
        if selected then
            local delta = selected.Position - args[1]
            if delta.Magnitude > 0.001 then
                args[2] = delta.Unit
                metrics.redirected += 1
                metrics.reason = "Redirected to " .. selected:GetFullName()
            end
        else
            metrics.reason = "No visible target inside circle"
        end
        return args
    end
    local function attach()
        if attached then return true end
        if type(getgc) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
            hookError = "Required function inspection APIs unavailable"
            return false
        end
        local ok, err = pcall(function()
            for _, fn in getgc() do
                if type(fn) == "function" and (not islclosure or islclosure(fn)) then
                    local envOk, env = pcall(getfenv, fn)
                    if envOk and env.script == gunScript then
                        local upsOk, ups = pcall(getUps, fn)
                        if upsOk then
                            for index, value in ups do
                                if value == fireRemote then
                                    local proxy = setmetatable({}, {__index = function(_, key) return fireRemote[key] end})
                                    function proxy:FireServer(...)
                                        metrics.shots += 1
                                        local args = table.pack(...)
                                        local ok, result = pcall(redirectArgs, args)
                                        if ok then args = result else
                                            metrics.errors += 1
                                            metrics.reason = tostring(result)
                                        end
                                        return fireRemote:FireServer(table.unpack(args, 1, args.n))
                                    end
                                    setUp(fn, index, proxy)
                                    attached = {fn = fn, index = index, proxy = proxy}
                                    return
                                end
                            end
                        end
                    end
                end
            end
        end)
        if not ok then hookError = tostring(err) end
        return attached ~= nil
    end
    attach()
    status:Set(attached and "Ready: players and drones; equipped firearms during gameplay only" or
        ("Silent aim unavailable: " .. (hookError or "waiting for GunClient")))
    local lastStatus
    local retry = 0
    ui:Connect(game:GetService("RunService").RenderStepped, function(dt)
        equipped, weapon = heldFirearm()
        local camera = workspace.CurrentCamera
        circle.Visible = cfg.enabled and equipped ~= nil and camera ~= nil
        if camera then
            local center = camera.ViewportSize / 2 - aimGui.AbsolutePosition
            circle.Position = UDim2.fromOffset(center.X, center.Y)
        end
        circle.Size = UDim2.fromOffset(cfg.radius*2, cfg.radius*2)
        stroke.Color = color()
        retry += dt
        if not attached and retry >= 3 then retry = 0; attach() end
        local message = not attached and ("Silent aim unavailable: " .. (hookError or "waiting for GunClient"))
            or not cfg.enabled and "Silent aim: off"
            or equipped and ("Silent aim: ready — " .. equipped.Name)
            or "Silent aim: equip a firearm"
        lastStatus = message
    end)
    local destroyBase = ui.Destroy
    function ui:Destroy()
        if attached then pcall(setUp, attached.fn, attached.index, fireRemote); attached = nil end
        saveAim()
        aimGui:Destroy()
        destroyBase(self)
    end
    -- Diagnostic access for verifying routing without firing a shot.
    ui.fpvAim = {config = cfg, circle = circle, redirectArgs = redirectArgs, metrics = metrics,
        isAttached = function() return attached ~= nil end}

    ui:Update()
end


