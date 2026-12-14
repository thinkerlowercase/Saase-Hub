-- Saase hub shared Rayfield Gen2 base.
local Base = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local ROOT = "https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/"

local function asset(path)
    local custom = getcustomasset or getsynasset
    if not custom or not isfile or not isfile(path) then return nil end
    return custom(path)
end

function Base.new(gameName)
    local env = getgenv()
    if env.SaaseHub then env.SaaseHub:Destroy() end
    local self = setmetatable({alive = true, connections = {}, marks = {},
        options = {players = true, names = true, inventory = true, drones = true,
            nameMode = "Display name", font = "Gotham", distance = 10000, antiAfk = false,
            backgroundFile = "logo.png", backgroundOpacity = 10, backgroundEnabled = true,
            droneFolderOpen = false, functionsExpanded = true, unlockFps = true,
            walkSpeed = 16, vehicleFlySpeed = 60, vehicleFly = false, noclip = false,
            walkSpeedEnabled = false, itemColors = {}},
        started = os.clock()}, {__index = Base})
    env.SaaseHub = self
    self.configPath = "Saase hub/" .. tostring(game.GameId) .. ".json"
    local loaded, configError = pcall(function()
        assert(makefolder and isfolder and writefile and readfile and isfile, "Filesystem unavailable")
        if not isfolder("Saase hub") then makefolder("Saase hub") end
        if isfile(self.configPath) then
            local saved = game:GetService("HttpService"):JSONDecode(readfile(self.configPath))
            for key, default in self.options do
                if typeof(saved[key]) == typeof(default) then self.options[key] = saved[key] end
            end
        end
    end)
    if not loaded then warn("Saase hub config: " .. tostring(configError)) end
    if not table.find({"Display name", "Username", "Both"}, self.options.nameMode) then self.options.nameMode = "Display name" end
    if not table.find({"Gotham", "Arial", "Code", "SourceSans", "RobotoMono", "Fantasy"}, self.options.font) then self.options.font = "Gotham" end
    self.options.distance = math.clamp(self.options.distance, 100, 20000)
    self.options.backgroundOpacity = math.clamp(self.options.backgroundOpacity, 0, 100)
    self:SaveConfig()
    local logo
    pcall(function()
        if writefile and isfile and not isfile("Saase-hub-logo.png") then
            writefile("Saase-hub-logo.png", game:HttpGet(ROOT .. "assets/logo.png"))
        end
        logo = asset("Saase-hub-logo.png")
        if not isfile("logo.png") then writefile("logo.png", readfile("Saase-hub-logo.png")) end
    end)
    local Rayfield = loadstring(game:HttpGet("https://sirius.menu/gen2"))()
    self.window = Rayfield:CreateWindow({name = "Saase hub", subtitle = gameName,
        icon = logo or "", showIcon = logo or "", showName = "Saase hub", sidebarLayout = true, theme = "default"})
    -- Saase owns per-game settings; Rayfield's name-derived flags must not override them.
    local createTab = self.window.CreateTab
    self.window.CreateTab = function(window, options)
        options = table.clone(options)
        options.forgetState = true
        local tab = createTab(window, options)
        local createDropdown = tab.CreateDropdown
        tab.CreateDropdown = function(owner, settings)
            settings = table.clone(settings)
            local callback = settings.callback
            if callback and not (settings.multiSelect or settings.MultiSelect) then
                settings.callback = function(value, ...)
                    -- Gen2 returns an array even for single-selection dropdowns.
                    if type(value) == "table" then value = value[1] end
                    if value ~= nil then callback(value, ...) end
                end
            end
            return createDropdown(owner, settings)
        end
        return tab
    end
    if self.window.topbarIcon then self.window.topbarIcon.Size = UDim2.fromOffset(56, 56) end
    if self.window.collapsedIcon then
        self.window.collapsedIcon.Size = UDim2.fromOffset(32, 32)
        self.window.collapsedIcon.ScaleType = Enum.ScaleType.Fit
    end
    -- Some executors return a custom-asset URI that never loads as an image.
    -- Render the shared RGBA texture directly in that case.
    task.delay(2, function()
        if not self.alive or self.window.unloaded then return end
        local icon = self.window.topbarIcon
        -- Share one decoded texture across the title, minimized button and background.
        local ok, err = pcall(function()
            local pixels = game:HttpGet(ROOT .. "assets/logo.rgba")
            assert(#pixels == 96 * 140 * 4, "Invalid logo texture")
            local image = game:GetService("AssetService"):CreateEditableImage({Size = Vector2.new(96, 140)})
            assert(image, "Logo texture memory unavailable")
            self.logoImage = image
            image:WritePixelsBuffer(Vector2.zero, Vector2.new(96, 140), buffer.fromstring(pixels))
            if not icon then
                icon = Instance.new("ImageLabel")
                icon.BackgroundTransparency = 1
                icon.Size = UDim2.fromOffset(56, 56)
                icon.Parent = self.window.topContainer
                self.window.topbarIcon = icon
            end
            icon.ImageContent = Content.fromObject(image)
            icon.ImageColor3 = Color3.new(1, 1, 1)
            icon.ScaleType = Enum.ScaleType.Fit
            icon.ImageTransparency = 0
            icon.Visible = true
            local minimized = self.window.collapsedIcon
            if minimized then
                minimized.ImageContent = Content.fromObject(image)
                minimized.ImageColor3 = Color3.new(1, 1, 1)
                minimized.ScaleType = Enum.ScaleType.Fit
            end
            if self.background and self.options.backgroundFile == "logo.png" then
                self.background.ImageContent = Content.fromObject(image)
            end
        end)
        if not ok then warn("Saase hub logo: " .. tostring(err)) end
    end)
    self.gui = Instance.new("ScreenGui")
    self.gui.Name = "SaaseHubESP"
    self.gui.ResetOnSpawn = false
    self.gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    self.functions = self.window:CreateTab({name = "Functions", icon = "code", customOrder = 10})
    self.scripts = self.functions
    self.functionChildren = {}
    self.functionSidebar = Instance.new("Frame")
    self.functionSidebar.Name = "FunctionSubtabs"
    self.functionSidebar.BackgroundTransparency = 1
    self.functionSidebar.Size = UDim2.new(1, -24, 0, 0)
    self.functionSidebar.AutomaticSize = Enum.AutomaticSize.Y
    self.functionSidebar.LayoutOrder = 20
    self.functionSidebar.Parent = self.window.tabList
    local childrenLayout = Instance.new("UIListLayout")
    childrenLayout.SortOrder = Enum.SortOrder.LayoutOrder
    childrenLayout.Padding = UDim.new(0, 3)
    childrenLayout.Parent = self.functionSidebar
    local indent = Instance.new("UIPadding")
    indent.PaddingLeft = UDim.new(0, 16)
    indent.Parent = self.functionSidebar
    local function refreshFunctions()
        self.functionSidebar.Visible = self.options.functionsExpanded
        self.functions.topbarItemTitle.Text = (self.options.functionsExpanded and "▼  " or "▶  ") .. "Functions"
    end
    -- This sidebar row is a folder header, not a content page.
    self.functions.Select = function() end
    self:Connect(self.functions.topbarItemInteract.MouseButton1Click, function()
        self.options.functionsExpanded = not self.options.functionsExpanded
        refreshFunctions()
        self:SaveConfig()
    end)
    refreshFunctions()
    local tab = self.window:CreateTab({name = "Player ESP", icon = "users", customOrder = 30})
    self.playerTab = tab
    local function toggle(name, key)
        tab:CreateToggle({name = name, value = self.options[key], callback = function(v)
            self.options[key] = v
            self:SaveConfig()
        end})
    end
    toggle("Player outlines", "players")
    toggle("Name ESP", "names")
    toggle("Inventory beneath name", "inventory")
    tab:CreateDropdown({name = "Name style", options = {"Display name", "Username", "Both"},
        value = self.options.nameMode, callback = function(v) self.options.nameMode = v; self:SaveConfig() end})
    tab:CreateSlider({name = "Maximum distance", range = {100, 20000}, increment = 100,
        value = self.options.distance, suffix = " studs", callback = function(v) self.options.distance = v; self:SaveConfig() end})
    self:SetupStuff()
    self.settings = self.window:CreateTab({name = "Settings", icon = "settings", customOrder = 40})
    local settings = self.settings
    settings:CreateSection({name = "Community"})
    settings:CreateButton({name = "Copy Discord invite", callback = function()
        local invite = "https://discord.gg/rhDJ5UCwYn"
        local copy = setclipboard or toclipboard
        local ok = copy and pcall(copy, invite)
        self:Notify(ok and "Discord invite copied" or ("Discord: " .. invite))
    end})
    settings:CreateSection({name = "Performance"})
    self.originalFpsCap = 60
    if type(getfpscap) == "function" then
        local ok, cap = pcall(getfpscap)
        if ok and type(cap) == "number" then self.originalFpsCap = cap end
    end
    local function applyFps()
        if type(setfpscap) ~= "function" then
            if self.options.unlockFps then self:Notify("FPS unlocking is unavailable in this executor") end
            return
        end
        local ok, err = pcall(setfpscap, self.options.unlockFps and 0 or self.originalFpsCap)
        if not ok then self:Notify("Could not change FPS cap: " .. tostring(err)) end
    end
    settings:CreateToggle({name = "Unlock FPS", value = self.options.unlockFps,
        callback = function(v) self.options.unlockFps = v; self:SaveConfig(); applyFps() end})
    applyFps()
    settings:CreateDropdown({name = "ESP font", options = {"Gotham", "Arial", "Code", "SourceSans", "RobotoMono", "Fantasy"},
        value = self.options.font, callback = function(v) self.options.font = v; self:SaveConfig() end})
    settings:CreateSection({name = "Anti-AFK"})
    settings:CreateToggle({name = "Prevent idle kick", value = self.options.antiAfk,
        callback = function(v) self.options.antiAfk = v; self:SaveConfig() end})
    self:Connect(LocalPlayer.Idled, function()
        if not self.options.antiAfk then return end
        local ok, err = pcall(function()
            local vu = game:GetService("VirtualUser")
            vu:CaptureController()
            vu:ClickButton2(Vector2.new(0, 0))
        end)
        if not ok then self:Notify("Anti-AFK unavailable: " .. tostring(err)) end
    end)
    settings:CreateSection({name = "Session"})
    local timer = settings:CreateText({text = "Session: 00:00:00"})
    local fpsText = settings:CreateText({text = "FPS: measuring..."})
    settings:CreateSection({name = "Background"})
    local filename = self.options.backgroundFile
    local opacity = self.options.backgroundOpacity / 100
    local background
    local function setBackground()
        local ok, err = pcall(function()
            assert(not filename:find("..", 1, true) and not filename:find(":") and filename:sub(1,1) ~= "/" and filename:sub(1,1) ~= "\\", "Use a workspace-relative image filename")
            local image = assert(asset(filename), "Could not load the image. Check the filename in your executor workspace.")
            if not background then
                background = Instance.new("ImageLabel")
                background.Name = "SaaseBackground"
                background.BackgroundTransparency = 1
                background.Size = UDim2.fromScale(1, 1)
                background.ScaleType = Enum.ScaleType.Crop
                background.ZIndex = 1
                background.Active = false
                background.Parent = self.window.main
                self.background = background
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(0, 12)
                corner.Parent = background
            end
            background.Image = image
            if filename == "logo.png" and self.logoImage then
                background.ImageContent = Content.fromObject(self.logoImage)
            end
            background.ImageTransparency = 1 - opacity
            background.Visible = true
            self.options.backgroundEnabled = true
            self:SaveConfig()
        end)
        if not ok then self:Notify(tostring(err)) end
    end
    settings:CreateInput({name = "Workspace image", value = filename, placeholder = "logo.png",
        callback = function(v) filename = v; self.options.backgroundFile = v; self:SaveConfig() end})
    settings:CreateButton({name = "Apply background", callback = setBackground})
    settings:CreateSlider({name = "Background opacity", range = {0, 100}, increment = 5, value = self.options.backgroundOpacity,
        suffix = "%", callback = function(v)
            opacity = v / 100
            self.options.backgroundOpacity = v
            self:SaveConfig()
            if background then background.ImageTransparency = 1 - opacity end
        end})
    settings:CreateButton({name = "Remove background", callback = function()
        self.options.backgroundEnabled = false
        self:SaveConfig()
        if background then background.Visible = false end
    end})
    if self.options.backgroundEnabled then setBackground() end
    settings:CreateButton({name = "Unload Saase hub", callback = function() self:Destroy() end})
    local frames, elapsed, update = 0, 0, 0
    self:Connect(RunService.RenderStepped, function(dt)
        frames += 1
        elapsed += dt
        update += dt
        if elapsed >= 1 then
            fpsText:Set("FPS: " .. math.floor(frames / elapsed + 0.5))
            local s = math.floor(os.clock() - self.started)
            timer:Set(string.format("Session: %02d:%02d:%02d", math.floor(s/3600), math.floor(s/60)%60, s%60))
            frames, elapsed = 0, 0
            self:SaveConfig()
        end
        if update >= 0.2 then
            update = 0
            self:Update()
        end
    end)
    self:Update()
    return self
end

function Base:SetupStuff()
    local hub = self
    local Input = game:GetService("UserInputService")
    local tab = self.window:CreateTab({name = "Stuff", icon = "wrench", customOrder = 35})
    self.stuffTab = tab
    self.options.walkSpeed = math.clamp(self.options.walkSpeed, 0, 200)
    self.options.vehicleFlySpeed = math.clamp(self.options.vehicleFlySpeed, 5, 300)
    local cfg = {fly = self.options.vehicleFly, noclip = self.options.noclip, speed = self.options.walkSpeedEnabled}
    local collisions, speeds = {}, {}
    local flight
    local function restoreCollisions()
        for part, value in collisions do if part.Parent then part.CanCollide = value end end
        table.clear(collisions)
    end
    local function restoreSpeeds()
        for humanoid, value in speeds do if humanoid.Parent then humanoid.WalkSpeed = value end end
        table.clear(speeds)
    end
    local function stopFlight()
        if not flight then return end
        flight.velocity:Destroy()
        flight.gyro:Destroy()
        if flight.part.Parent then
            flight.part.AssemblyLinearVelocity = Vector3.zero
            flight.part.AssemblyAngularVelocity = Vector3.zero
        end
        flight = nil
    end
    tab:CreateSection({name = "Movement"})
    tab:CreateToggle({name = "Vehicle fly", value = cfg.fly, callback = function(value)
        cfg.fly = value
        hub.options.vehicleFly = value; hub:SaveConfig()
        if not value then stopFlight() end
    end})
    tab:CreateSlider({name = "Vehicle fly speed", range = {5, 300}, increment = 5,
        value = self.options.vehicleFlySpeed, suffix = " studs/s", callback = function(value) hub.options.vehicleFlySpeed = value; hub:SaveConfig() end})
    tab:CreateText({text = "Sit in a vehicle to fly.\nWASD: move | Space / E: up | Ctrl / Q: down"})
    tab:CreateToggle({name = "Noclip", value = cfg.noclip, callback = function(value)
        cfg.noclip = value
        hub.options.noclip = value; hub:SaveConfig()
        if not value then restoreCollisions() end
    end})
    tab:CreateToggle({name = "Walkspeed", value = cfg.speed, callback = function(value)
        cfg.speed = value
        hub.options.walkSpeedEnabled = value; hub:SaveConfig()
        if not value then restoreSpeeds() end
    end})
    tab:CreateSlider({name = "Walkspeed value", range = {0, 200}, increment = 1,
        value = self.options.walkSpeed, suffix = " studs/s", callback = function(value) hub.options.walkSpeed = value; hub:SaveConfig() end})
    self:Connect(RunService.Stepped, function()
        local character = LocalPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        for part, value in collisions do
            if not part.Parent or not character or not part:IsDescendantOf(character) then
                if part.Parent then part.CanCollide = value end
                collisions[part] = nil
            end
        end
        for oldHumanoid, value in speeds do
            if oldHumanoid ~= humanoid then
                if oldHumanoid.Parent then oldHumanoid.WalkSpeed = value end
                speeds[oldHumanoid] = nil
            end
        end
        if not humanoid or humanoid.Health <= 0 then stopFlight(); return end
        if cfg.noclip then
            for _, part in character:GetDescendants() do
                if part:IsA("BasePart") then
                    if collisions[part] == nil then collisions[part] = part.CanCollide end
                    part.CanCollide = false
                end
            end
        end
        if cfg.speed then
            if speeds[humanoid] == nil then speeds[humanoid] = humanoid.WalkSpeed end
            humanoid.WalkSpeed = hub.options.walkSpeed
        end
        local seat = humanoid.SeatPart
        local part = seat and seat.AssemblyRootPart
        if flight and (not cfg.fly or flight.part ~= part or not part or part.Anchored) then stopFlight() end
        if cfg.fly and part and not part.Anchored and not flight then
            local velocity = Instance.new("BodyVelocity")
            velocity.Name = "SaaseVehicleFlyVelocity"
            velocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            velocity.Velocity = Vector3.zero
            velocity.Parent = part
            local gyro = Instance.new("BodyGyro")
            gyro.Name = "SaaseVehicleFlyGyro"
            gyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
            gyro.P = 120000
            gyro.CFrame = part.CFrame
            gyro.Parent = part
            flight = {part = part, velocity = velocity, gyro = gyro}
        end
        if flight and workspace.CurrentCamera then
            local camera = workspace.CurrentCamera
            local direction = Vector3.zero
            if not Input:GetFocusedTextBox() and not hub.window._recordingKeybind then
                if Input:IsKeyDown(Enum.KeyCode.W) then direction += camera.CFrame.LookVector end
                if Input:IsKeyDown(Enum.KeyCode.S) then direction -= camera.CFrame.LookVector end
                if Input:IsKeyDown(Enum.KeyCode.D) then direction += camera.CFrame.RightVector end
                if Input:IsKeyDown(Enum.KeyCode.A) then direction -= camera.CFrame.RightVector end
                if Input:IsKeyDown(Enum.KeyCode.E) or Input:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
                if Input:IsKeyDown(Enum.KeyCode.Q) or Input:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.yAxis end
            end
            flight.velocity.Velocity = direction.Magnitude > 0 and direction.Unit * hub.options.vehicleFlySpeed or Vector3.zero
            flight.gyro.CFrame = CFrame.lookAt(part.Position, part.Position + camera.CFrame.LookVector)
        end
    end)
    self.cleanupStuff = function()
        cfg.fly, cfg.noclip, cfg.speed = false, false, false
        stopFlight(); restoreCollisions(); restoreSpeeds()
    end
end

-- Clickable Rayfield folder header with collapsible child controls.
function Base:CreateFunctionTab(name, icon)
    local tab = self.window:CreateTab({name = name, icon = icon, customOrder = 20 + #self.functionChildren})
    tab.topbarItem.Parent = self.functionSidebar
    tab.topbarItem.Size = UDim2.new(1, 0, 0, 36)
    table.insert(self.functionChildren, tab)
    if self.options.functionsExpanded then tab:Select() else self.playerTab:Select() end
    return tab
end

function Base:CreateFolder(tab, name, stateKey)
    local hub = self
    local folder = {children = {}, open = self.options[stateKey] == true}
    local header
    function folder:Refresh()
        header.title.Text = (self.open and "▼  " or "▶  ") .. name
        for _, control in self.children do control.main.Visible = self.open end
    end
    header = tab:CreateButton({name = name, callback = function()
        folder.open = not folder.open
        hub.options[stateKey] = folder.open
        hub:SaveConfig()
        folder:Refresh()
    end})
    function folder:Add(control)
        table.insert(self.children, control)
        self:Refresh()
        return control
    end
    folder:Refresh()
    return folder
end

function Base:SaveConfig()
    local ok, err = pcall(function()
        local encoded = game:GetService("HttpService"):JSONEncode(self.options)
        if encoded == self.savedConfig then return end
        if not isfolder("Saase hub") then makefolder("Saase hub") end
        writefile(self.configPath, encoded)
        self.savedConfig = encoded
    end)
    if not ok and not self.configWarning then
        self.configWarning = true
        warn("Saase hub could not save settings: " .. tostring(err))
    end
    return ok
end

function Base:Connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(self.connections, c)
    return c
end

function Base:Notify(text)
    self.window:Notify({title = "Saase hub", content = text})
end

function Base:Name(player)
    if self.options.nameMode == "Username" then return player.Name end
    if self.options.nameMode == "Both" then return player.DisplayName .. " (@" .. player.Name .. ")" end
    return player.DisplayName
end

function Base:Inventory(player)
    local names, counts = {}, {}
    local backpack = player:FindFirstChildOfClass("Backpack")
    for _, container in {backpack or false, player.Character or false} do
        if container then
            for _, item in container:GetChildren() do
                if item:IsA("Tool") then
                    if not counts[item.Name] then table.insert(names, item.Name); counts[item.Name] = 0 end
                    counts[item.Name] += 1
                end
            end
        end
    end
    table.sort(names)
    self.itemColors = self.options.itemColors
    self.inventoryLabels = self.inventoryLabels or {}
    local plain, rich = {}, {}
    for _, name in names do
        if type(self.itemColors[name]) ~= "string" or not self.itemColors[name]:match("^%x%x%x%x%x%x$") then
            self.itemColors[name] = Color3.fromHSV(math.random(), 0.55 + math.random() * 0.3, 1):ToHex()
        end
        local label = (counts[name] > 1 and (tostring(counts[name]) .. "x ") or "") .. name
        table.insert(plain, label)
        local escaped = label:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
        table.insert(rich, '<font color="#' .. self.itemColors[name] .. '">' .. escaped .. '</font>')
    end
    local text = table.concat(plain, ", ")
    if text ~= "" then self.inventoryLabels[text] = table.concat(rich, ", ") end
    return text
end

function Base:Mark(model, part, text, color, outline, labels, seen)
    seen[model] = true
    local mark = self.marks[model]
    if not mark then
        local h = Instance.new("Highlight")
        h.Adornee = model
        h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        h.FillTransparency = 0.75
        h.OutlineTransparency = 0
        h.Parent = self.gui
        local b = Instance.new("BillboardGui")
        b.AlwaysOnTop = true
        b.Size = UDim2.fromOffset(340, 110)
        b.StudsOffsetWorldSpace = Vector3.new(0, model:FindFirstChildOfClass("Humanoid") and 3.5 or 2, 0)
        b.Parent = self.gui
        local label = Instance.new("TextLabel")
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.TextSize = 14
        label.TextStrokeTransparency = 0.2
        label.TextWrapped = true
        label.RichText = true
        label.Parent = b
        mark = {highlight = h, billboard = b, label = label}
        self.marks[model] = mark
    end
    local camera = workspace.CurrentCamera
    local distance = camera and (camera.CFrame.Position - part.Position).Magnitude or math.huge
    local visible = distance <= self.options.distance
    mark.highlight.Enabled = visible and outline
    mark.highlight.FillColor = color
    mark.highlight.OutlineColor = color
    mark.billboard.Adornee = part
    mark.billboard.Enabled = visible and labels
    mark.billboard.MaxDistance = self.options.distance
    local lines = string.split(text, "\n")
    for i, line in lines do
        lines[i] = self.inventoryLabels and self.inventoryLabels[line]
            or line:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
    end
    mark.label.Text = table.concat(lines, "\n")
    mark.label.TextColor3 = color
    mark.label.Font = Enum.Font[self.options.font] or Enum.Font.Gotham
end

function Base:Update()
    if not self.alive then return end
    self.inventoryLabels = {}
    local seen = {}
    if not self.customPlayerESP then
    for _, p in Players:GetPlayers() do
        local char = p.Character
        local part = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
        if p ~= LocalPlayer and char and part then
            local lines = {}
            if self.options.names then table.insert(lines, self:Name(p)) end
            if self.options.inventory then table.insert(lines, self:Inventory(p)) end
            self:Mark(char, part, table.concat(lines, "\n"), Color3.fromRGB(100, 210, 255),
                self.options.players, self.options.names or self.options.inventory, seen)
        end
    end
    end
    if self.updateGame then self.updateGame(self, seen) end
    for model, mark in self.marks do
        if not seen[model] or not model:IsDescendantOf(workspace) then
            mark.highlight:Destroy()
            mark.billboard:Destroy()
            self.marks[model] = nil
        end
    end
end

function Base:Destroy()
    if not self.alive then return end
    if self.cleanupStuff then self.cleanupStuff() end
    self:SaveConfig()
    if self.originalFpsCap and type(setfpscap) == "function" then pcall(setfpscap, self.originalFpsCap) end
    self.alive = false
    for _, c in self.connections do c:Disconnect() end
    if self.gui then self.gui:Destroy() end
    if self.logoImage then self.logoImage:Destroy() end
    if self.window and not self.window.unloaded then self.window:Unload() end
    if getgenv().SaaseHub == self then getgenv().SaaseHub = nil end
end

return Base
