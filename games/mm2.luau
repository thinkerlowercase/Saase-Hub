-- MM2 main actions. Shares the FPV aim UI and function-upvalue proxy approach.
local function setupMain(hub, state)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local CollectionService = game:GetService("CollectionService")
    local player = Players.LocalPlayer
    local cfg = {autoGrab = false, enabled = false, knifeEnabled = false, radius = 150, closest = false, color = {255,255,255}}
    local path = "Saase hub/66654135.main.json"
    pcall(function()
        local saved = game:GetService("HttpService"):JSONDecode(readfile(path))
        for _, key in {"autoGrab", "enabled", "knifeEnabled", "closest"} do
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
    tab:CreateToggle({name = "Knife throw silent aim", value = cfg.knifeEnabled,
        callback = function(value) cfg.knifeEnabled = value; save() end})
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
    local function heldKnife()
        if not state.active() or not aliveRoot() or state.role(player) ~= "Murderer" then return nil end
        local knife = player.Character:FindFirstChild("Knife")
        local events = knife and knife:FindFirstChild("Events")
        return knife and knife:IsA("Tool") and events and events:FindFirstChild("KnifeThrown") and knife or nil
    end
    local function activeWeapon()
        local gun = cfg.enabled and heldGun()
        if gun then return gun, "gun" end
        local knife = cfg.knifeEnabled and heldKnife()
        if knife then return knife, "knife" end
        return nil
    end
    local target
    local targetReason = "Waiting for the murderer"
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local function chooseTarget(origin, kind)
        local camera = workspace.CurrentCamera
        if not camera then return nil end
        local center = UserInputService:GetMouseLocation()
        local best, distance = nil, math.huge
        targetReason = kind == "knife" and "Waiting for a living target" or "Waiting for the murderer"
        for _, other in Players:GetPlayers() do
            local role = state.role(other)
            local validRole = kind == "knife" and role and role ~= "Murderer" or kind == "gun" and role == "Murderer"
            if other ~= player and other:GetAttribute("Alive") == true and validRole then
                local char = other.Character
                local humanoid = char and char:FindFirstChildOfClass("Humanoid")
                local head = char and char:FindFirstChild("Head")
                if head and humanoid and humanoid.Health > 0 and not char:FindFirstChildOfClass("ForceField") then
                    targetReason = "Target is outside the circle"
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
                        else targetReason = "A wall is blocking the shot" end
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
    local attachments, attachedGun, attachedKind, hookError = {}, nil, nil, nil
    local metrics = {shots = 0, redirected = 0, errors = 0, reason = "Waiting for a shot"}
    local function detach()
        for _, record in attachments do
            pcall(function()
                if getUps(record.fn)[record.index] == record.proxy then setUp(record.fn,record.index,record.original) end
            end)
        end
        table.clear(attachments)
        attachedGun = nil
        attachedKind = nil
    end
    local function redirect(gun, kind, args)
        local equipped, equippedKind = activeWeapon()
        if not hub.alive or equipped ~= gun or equippedKind ~= kind then
            metrics.reason = "No active equipped weapon"; return args
        end
        local origin = typeof(args[1]) == "CFrame" and args[1].Position
            or typeof(args[1]) == "Vector3" and args[1] or nil
        if not origin or (typeof(args[2]) ~= "CFrame" and typeof(args[2]) ~= "Vector3") then
            metrics.reason = "Unexpected shot arguments: "..typeof(args[1])..", "..typeof(args[2]); return args
        end
        local selected = chooseTarget(origin, kind)
        if selected then
            args[2] = typeof(args[2]) == "CFrame" and CFrame.new(selected.Position) or selected.Position
            metrics.redirected += 1
            metrics.reason = "Redirected to "..selected.Parent.Name
        else
            metrics.reason = targetReason
        end
        return args
    end
    local function attach(gun, kind)
        if not gun then return end
        if type(getgc) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
            hookError = "Required function APIs unavailable"; return
        end
        local client = gun:FindFirstChild(kind == "knife" and "KnifeClient" or "GunClient")
        local original = kind == "knife" and gun:FindFirstChild("Events") or gun
        local remoteName = kind == "knife" and "KnifeThrown" or "Shoot"
        local remote = original and original:FindFirstChild(remoteName)
        if not client or not remote or not remote:IsA("RemoteEvent") then return end
        local shootProxy = {}
        function shootProxy:FireServer(...)
            metrics.shots += 1
            local args = table.pack(...)
            local ok, result = pcall(redirect,gun,kind,args)
            if ok then args = result else metrics.errors += 1; metrics.reason = tostring(result) end
            return remote:FireServer(table.unpack(args,1,args.n))
        end
        local proxy = setmetatable({}, {__index = function(_,key)
            if key == remoteName then return shootProxy end
            local value = original[key]
            if type(value) == "function" then return function(_,...) return value(original,...) end end
            return value
        end, __newindex = function(_,key,value) original[key] = value end})
        local ok, err = pcall(function()
            for _, fn in getgc() do
                if type(fn) == "function" and (not islclosure or islclosure(fn)) then
                    local envOk, env = pcall(getfenv,fn)
                    if envOk and env.script == client then
                        local upsOk, ups = pcall(getUps,fn)
                        if upsOk then
                            for index, value in ups do
                                if value == original then
                                    setUp(fn,index,proxy)
                                    table.insert(attachments,{fn=fn,index=index,proxy=proxy,original=original})
                                end
                            end
                        end
                    end
                end
            end
        end)
        if not ok then hookError = tostring(err) end
        if #attachments > 0 then attachedGun = gun; attachedKind = kind; hookError = nil end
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
        if grabbing or hub.mm2.flinging or not cfg.autoGrab or not state.active() or os.clock() < nextGrab or gunOwned() then return end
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
                if not hub.alive or hub.mm2.flinging or not cfg.autoGrab or not state.active() or gunOwned()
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
        local gun, kind = activeWeapon()
        if attachedGun and (attachedGun ~= gun or attachedKind ~= kind) then detach() end
        retry += dt
        if gun and not attachedGun and retry >= 2 then retry = 0; attach(gun, kind) end
        local camera = workspace.CurrentCamera
        circle.Visible = gun ~= nil and camera ~= nil
        local mouse = UserInputService:GetMouseLocation()
        circle.Position = UDim2.fromOffset(mouse.X,mouse.Y)
        circle.Size = UDim2.fromOffset(cfg.radius*2,cfg.radius*2)
        stroke.Color = color()
        local label = kind == "knife" and "Knife aim: " or "Silent aim: "
        local text = not cfg.enabled and not cfg.knifeEnabled and "Silent aim: off"
            or not gun and "Silent aim: equip an enabled weapon during a round"
            or attachedGun and (label..metrics.reason) or (label..(hookError or "attaching..."))
        if text ~= lastStatus then lastStatus = text; status:Set(text) end
        local grabText = not cfg.autoGrab and "Auto grab: off" or grabbing and "Auto grab: collecting gun"
            or gunOwned() and "Auto grab: you have the gun" or "Auto grab: waiting for the gun to drop"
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

-- Murder Mystery 2 | Universe ID: 66654135 | Place ID: 142823291
-- Shared UI is created by loader.luau and passed into this module.
local function setupFling(hub, state)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local player = Players.LocalPlayer
    local tab = hub:CreateFunctionTab("Fling", "laugh")
    if tab.topbarItemIcon then
        local icon = tab.topbarItemIcon
        icon.Image = ""
        local emoji = Instance.new("TextLabel")
        emoji.Name = "LaughingEmoji"
        emoji.BackgroundTransparency = 1
        emoji.Size = UDim2.fromScale(1, 1)
        emoji.Text = "😂"
        emoji.TextScaled = true
        emoji.ZIndex = icon.ZIndex + 1
        emoji.Parent = icon
    end
    local session
    local function restore()
        local current = session
        session = nil
        hub.mm2.flinging = false
        if not current then return end
        for part, value in current.collisions do
            if part.Parent then part.CanCollide = value end
        end
        if current.humanoid.Parent then current.humanoid.AutoRotate = current.autoRotate end
        if player.Character == current.character and current.root.Parent then
            current.root.AssemblyLinearVelocity = Vector3.zero
            current.root.AssemblyAngularVelocity = Vector3.zero
            if current.humanoid.Health > 0 then current.root.CFrame = current.origin end
        end
    end
    local function fling(role)
        if session then hub:Notify("A fling is already in progress"); return end
        if not state.active() then hub:Notify("Wait for a round to start"); return end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not root or root.Anchored or not humanoid or humanoid.Health <= 0 or player:GetAttribute("Alive") ~= true then
            hub:Notify("Your character must be alive and able to move"); return
        end
        if humanoid.SeatPart then hub:Notify("Leave your seat before flinging"); return end
        local target, targetRoot, best = nil, nil, math.huge
        for _, other in Players:GetPlayers() do
            local otherRole = state.role(other)
            if other ~= player and (otherRole == role or role == "Sheriff" and otherRole == "Hero") then
                local char = other.Character
                local part = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if part and hum and hum.Health > 0 and not char:FindFirstChildOfClass("ForceField") then
                    local distance = (part.Position - root.Position).Magnitude
                    if distance < best then target, targetRoot, best = other, part, distance end
                end
            end
        end
        if not target then hub:Notify("No living " .. string.lower(role) .. " found"); return end
        local current = {character = character, root = root, humanoid = humanoid, origin = root.CFrame,
            autoRotate = humanoid.AutoRotate, collisions = {}}
        for _, part in character:GetDescendants() do
            if part:IsA("BasePart") then current.collisions[part] = part.CanCollide end
        end
        session = current
        hub.mm2.flinging = true
        hub.mm2.clearCollisions()
        humanoid.AutoRotate = false
        task.spawn(function()
            local ok, err = pcall(function()
                local started = os.clock()
                while session == current and hub.alive and state.active() and os.clock() - started < 1.2 do
                    if player.Character ~= character or humanoid.Health <= 0 or not root.Parent
                        or not targetRoot.Parent or target.Character ~= targetRoot.Parent or not state.role(target) then break end
                    for part in current.collisions do if part.Parent then part.CanCollide = true end end
                    local angle = (os.clock() - started) * 35
                    local offset = Vector3.new(math.cos(angle), 0.1, math.sin(angle)) * 0.65
                    root.CFrame = CFrame.new(targetRoot.Position + offset)
                    root.AssemblyLinearVelocity = -offset.Unit * 10000 + Vector3.new(0, 10000, 0)
                    root.AssemblyAngularVelocity = Vector3.new(100000, 100000, 100000)
                    RunService.RenderStepped:Wait()
                    if session ~= current or not root.Parent then break end
                    root.AssemblyLinearVelocity = Vector3.zero
                    root.AssemblyAngularVelocity = Vector3.zero
                    RunService.Heartbeat:Wait()
                end
            end)
            if session == current then restore() end
            if not ok and hub.alive then hub:Notify("Fling stopped; returned to your starting position"); warn(tostring(err)) end
        end)
    end
    tab:CreateButton({name = "Fling sheriff", callback = function() fling("Sheriff") end})
    tab:CreateButton({name = "Fling murderer", callback = function() fling("Murderer") end})
    local destroy = hub.Destroy
    hub.Destroy = function(self) restore(); destroy(self) end
end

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
    tab:CreateText({text = "Murderer: red | Sheriff / gun holder: blue | Innocents: green"})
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
        if not cfg.antiFling or hub.mm2 and hub.mm2.flinging then return end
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
    local state = {
        active = function() return roundActive end,
        role = function(player)
            if not roundActive or player:GetAttribute("Alive") ~= true or os.clock()-lastRoles >= 4 then return nil end
            local data = roles[player.Name]
            return data and not data.Dead and not data.Killed and data.Role or nil
        end,
    }
    setupMain(hub, state)
    setupFling(hub, state)
    tab:Select()
end