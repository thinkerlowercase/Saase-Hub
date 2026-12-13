-- MM2 main actions. Shares the FPV aim UI and function-upvalue proxy approach.
return function(hub, state)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local CollectionService = game:GetService("CollectionService")
    local player = Players.LocalPlayer
    local cfg = {autoGrab = false, enabled = false, radius = 150, closest = false, color = {255,255,255}}
    local path = "Saase hub/66654135.main.json"
    pcall(function()
        local saved = game:GetService("HttpService"):JSONDecode(readfile(path))
        for _, key in {"autoGrab", "enabled", "closest"} do
            if type(saved[key]) == "boolean" then cfg[key] = saved[key] end
        end
        if type(saved.radius) == "number" then cfg.radius = math.clamp(saved.radius,25,600) end
        if type(saved.color) == "table" and #saved.color == 3 then
            local valid = true
            for _, value in saved.color do
                if type(value) ~= "number" or value < 0 or value > 255 then valid = false end
            end
            if valid then cfg.color = saved.color end
        end
    end)
    local function save()
        pcall(function() writefile(path, game:GetService("HttpService"):JSONEncode(cfg)) end)
    end
    local tab = hub:CreateFunctionTab("Main", "crosshair")
    local index = table.find(hub.functionChildren, tab)
    if index then table.remove(hub.functionChildren, index) end
    table.insert(hub.functionChildren, 1, tab)
    for order, child in hub.functionChildren do child.topbarItem.LayoutOrder = 19 + order end
    tab:CreateToggle({name = "Auto grab gun", value = cfg.autoGrab,
        callback = function(value) cfg.autoGrab = value; save() end})
    tab:CreateToggle({name = "Sheriff gun silent aim", value = cfg.enabled,
        callback = function(value) cfg.enabled = value; save() end})
    tab:CreateToggle({name = "Target closest to mouse", value = cfg.closest,
        callback = function(value) cfg.closest = value; save() end})
    tab:CreateSlider({name = "Circle radius", range = {25,600}, increment = 5, value = cfg.radius,
        suffix = " px", callback = function(value) cfg.radius = value; save() end})
    local function color() return Color3.fromRGB(cfg.color[1],cfg.color[2],cfg.color[3]) end
    tab:CreateColorPicker({name = "Circle color", color = color(), callback = function(value)
        cfg.color = {math.round(value.R*255),math.round(value.G*255),math.round(value.B*255)}; save()
    end})
    local status = tab:CreateText({text = "Silent aim: off"})
    local grabStatus = tab:CreateText({text = "Auto grab: off"})
    local gui = Instance.new("ScreenGui")
    gui.Name = "SaaseMM2AimCircle"
    gui.IgnoreGuiInset = true
    gui.ResetOnSpawn = false
    gui.Parent = hub.gui.Parent
    local circle = Instance.new("Frame")
    circle.BackgroundTransparency = 1
    circle.AnchorPoint = Vector2.new(.5,.5)
    circle.Visible = false
    circle.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1,0)
    corner.Parent = circle
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1.5
    stroke.Parent = circle
    local function gunOwned()
        for _, container in {player.Character or false, player:FindFirstChildOfClass("Backpack") or false} do
            if container and container:FindFirstChild("Gun") then return true end
        end
        return false
    end
    local function aliveRoot()
        local char = player.Character
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        return player:GetAttribute("Alive") == true and humanoid and humanoid.Health > 0
            and char:FindFirstChild("HumanoidRootPart") or nil
    end
    local function heldGun()
        if not state.active() or not aliveRoot() then return nil end
        local role = state.role(player)
        -- The gun can be picked up before replicated role data changes to Hero.
        if role == "Murderer" then return nil end
        local gun = player.Character:FindFirstChild("Gun")
        return gun and gun:IsA("Tool") and gun:FindFirstChild("Shoot") and gun or nil
    end
    local target
    local targetReason = "No active murderer"
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local function chooseTarget(origin)
        local camera = workspace.CurrentCamera
        if not camera then return nil end
        local center = UserInputService:GetMouseLocation()
        local best, distance = nil, math.huge
        targetReason = "No active murderer"
        for _, other in Players:GetPlayers() do
            if other ~= player and other:GetAttribute("Alive") == true and state.role(other) == "Murderer" then
                local char = other.Character
                local humanoid = char and char:FindFirstChildOfClass("Humanoid")
                local head = char and char:FindFirstChild("Head")
                if head and humanoid and humanoid.Health > 0 and not char:FindFirstChildOfClass("ForceField") then
                    targetReason = "Murderer outside circle"
                    local point, visible = camera:WorldToScreenPoint(head.Position)
                    local d = (Vector2.new(point.X,point.Y)-center).Magnitude
                    local score = not cfg.closest and target == head and -1 or d
                    if visible and d <= cfg.radius and score < distance then
                        -- Match MM2 WeaponService's passthrough and transparent-part filtering.
                        local ignore = {player.Character,camera}
                        for _, object in CollectionService:GetTagged("WeaponPassthrough") do table.insert(ignore,object) end
                        local clear = false
                        for _ = 1,128 do
                            rayParams.FilterDescendantsInstances = ignore
                            local hit = workspace:Raycast(origin,head.Position-origin,rayParams)
                            if not hit or hit.Instance:IsDescendantOf(char) then clear = true; break end
                            if hit.Instance.Transparency ~= 1 then break end
                            table.insert(ignore,hit.Instance)
                        end
                        if clear then best, distance = head,score
                        else targetReason = "Murderer behind a wall" end
                    end
                end
            end
        end
        target = best
        if best then targetReason = "Target acquired" end
        return best
    end
    local getUps = getupvalues or (debug and debug.getupvalues)
    local setUp = setupvalue or (debug and debug.setupvalue)
    local attachments, attachedGun, hookError = {}, nil, nil
    local metrics = {shots = 0, redirected = 0, errors = 0, reason = "Waiting for a shot"}
    local function detach()
        for _, record in attachments do
            pcall(function()
                if getUps(record.fn)[record.index] == record.proxy then setUp(record.fn,record.index,record.original) end
            end)
        end
        table.clear(attachments)
        attachedGun = nil
    end
    local function redirect(gun, args)
        if not hub.alive or not cfg.enabled or heldGun() ~= gun then
            metrics.reason = "No active equipped gun"; return args
        end
        local origin = typeof(args[1]) == "CFrame" and args[1].Position
            or typeof(args[1]) == "Vector3" and args[1] or nil
        if not origin or (typeof(args[2]) ~= "CFrame" and typeof(args[2]) ~= "Vector3") then
            metrics.reason = "Unexpected shot arguments: "..typeof(args[1])..", "..typeof(args[2]); return args
        end
        local selected = chooseTarget(origin)
        if selected then
            args[2] = typeof(args[2]) == "CFrame" and CFrame.new(selected.Position) or selected.Position
            metrics.redirected += 1
            metrics.reason = "Redirected to "..selected.Parent.Name
        else
            metrics.reason = targetReason
        end
        return args
    end
    local function attach(gun)
        if not gun then return end
        if type(getgc) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
            hookError = "Required function APIs unavailable"; return
        end
        local client = gun:FindFirstChild("GunClient")
        local remote = gun:FindFirstChild("Shoot")
        if not client or not remote or not remote:IsA("RemoteEvent") then return end
        local shootProxy = {}
        function shootProxy:FireServer(...)
            metrics.shots += 1
            local args = table.pack(...)
            local ok, result = pcall(redirect,gun,args)
            if ok then args = result else metrics.errors += 1; metrics.reason = tostring(result) end
            return remote:FireServer(table.unpack(args,1,args.n))
        end
        local proxy = setmetatable({}, {__index = function(_,key)
            if key == "Shoot" then return shootProxy end
            local value = gun[key]
            if type(value) == "function" then return function(_,...) return value(gun,...) end end
            return value
        end, __newindex = function(_,key,value) gun[key] = value end})
        local ok, err = pcall(function()
            for _, fn in getgc() do
                if type(fn) == "function" and (not islclosure or islclosure(fn)) then
                    local envOk, env = pcall(getfenv,fn)
                    if envOk and env.script == client then
                        local upsOk, ups = pcall(getUps,fn)
                        if upsOk then
                            for index, value in ups do
                                if value == gun then
                                    setUp(fn,index,proxy)
                                    table.insert(attachments,{fn=fn,index=index,proxy=proxy,original=gun})
                                end
                            end
                        end
                    end
                end
            end
        end)
        if not ok then hookError = tostring(err) end
        if #attachments > 0 then attachedGun = gun; hookError = nil end
    end
    local grabbing, nextGrab, returnRoot, returnFrame = false, 0, nil, nil
    local function restorePosition()
        if returnRoot and returnRoot.Parent and player.Character == returnRoot.Parent then
            pcall(function()
                returnRoot.CFrame = returnFrame
                returnRoot.AssemblyLinearVelocity = Vector3.zero
                returnRoot.AssemblyAngularVelocity = Vector3.zero
            end)
        end
        returnRoot, returnFrame = nil,nil
    end
    local function touch(root,part)
        if type(firetouchinterest) == "function" then
            pcall(function() firetouchinterest(root,part,0); firetouchinterest(root,part,1) end)
        end
    end
    local function tryGrab()
        if grabbing or not cfg.autoGrab or not state.active() or os.clock() < nextGrab or gunOwned() then return end
        local root = aliveRoot()
        if not root or root.Anchored or state.role(player) ~= "Innocent" then return end
        local drop, part
        for object, kind in hub.mm2.tracked do
            if kind == "gun" and object:IsDescendantOf(workspace) then
                local candidate = object:IsA("BasePart") and object or object:FindFirstChildWhichIsA("BasePart",true)
                if candidate and (not part or (candidate.Position-root.Position).Magnitude < (part.Position-root.Position).Magnitude) then
                    drop,part = object,candidate
                end
            end
        end
        if not part then return end
        grabbing = true
        nextGrab = os.clock()+2
        task.spawn(function()
            local ok,err = pcall(function()
                touch(root,part)
                task.wait(.3)
                if not hub.alive or not cfg.autoGrab or not state.active() or gunOwned()
                    or aliveRoot() ~= root or not drop:IsDescendantOf(workspace) or not part.Parent then return end
                returnRoot,returnFrame = root,root.CFrame
                root.CFrame = CFrame.new(part.Position+Vector3.new(0,1.5,0))*root.CFrame.Rotation
                root.AssemblyLinearVelocity = Vector3.zero
                touch(root,part)
                task.wait(.18)
            end)
            restorePosition()
            grabbing = false
            if not ok and hub.alive then warn("Saase hub auto grab: "..tostring(err)) end
        end)
    end
    local retry, lastStatus, lastGrabStatus = 0,nil,nil
    hub:Connect(RunService.RenderStepped,function(dt)
        local gun = heldGun()
        if attachedGun and (attachedGun ~= gun or not cfg.enabled) then detach() end
        retry += dt
        if cfg.enabled and gun and not attachedGun and retry >= 2 then retry = 0; attach(gun) end
        local camera = workspace.CurrentCamera
        circle.Visible = cfg.enabled and gun ~= nil and camera ~= nil
        local mouse = UserInputService:GetMouseLocation()
        circle.Position = UDim2.fromOffset(mouse.X,mouse.Y)
        circle.Size = UDim2.fromOffset(cfg.radius*2,cfg.radius*2)
        stroke.Color = color()
        local text = not cfg.enabled and "Silent aim: off" or not gun and "Silent aim: equip the sheriff gun"
            or attachedGun and ("Silent aim: "..metrics.reason) or ("Silent aim: "..(hookError or "attaching..."))
        if text ~= lastStatus then lastStatus = text; status:Set(text) end
        local grabText = not cfg.autoGrab and "Auto grab: off" or grabbing and "Auto grab: collecting gun"
            or gunOwned() and "Auto grab: gun collected" or "Auto grab: waiting for dropped gun"
        if grabText ~= lastGrabStatus then lastGrabStatus = grabText; grabStatus:Set(grabText) end
    end)
    local elapsed = 0
    hub:Connect(RunService.Heartbeat,function(dt)
        elapsed += dt
        if elapsed >= .2 then elapsed = 0; tryGrab() end
    end)
    local destroy = hub.Destroy
    hub.Destroy = function(self)
        restorePosition(); detach(); save(); gui:Destroy(); destroy(self)
    end
    hub.mm2.main = {config=cfg,metrics=metrics}
end