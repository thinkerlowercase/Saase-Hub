-- Arsenal: enemy ESP, local weapon appearance and shared firing-path aim.
return function(hub)
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local HttpService = game:GetService("HttpService")
    local player = Players.LocalPlayer
    local cfg = {enabled = false, radius = 150, hitLocation = "Head", skins = false, hex = "FF0000", transparency = 0.35, neon = true, colorMode = "Custom hex", wireframe = false, wireScale = 0.5, disableEmotes = true}
    local path = "Saase hub/111958650.main.json"
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        for key, default in cfg do
            if typeof(saved[key]) == typeof(default) then cfg[key] = saved[key] end
        end
    end)
    cfg.radius = math.clamp(cfg.radius, 25, 600)
    cfg.transparency = math.clamp(cfg.transparency, 0, 1)
    cfg.wireScale = math.clamp(cfg.wireScale, 0.1, 2)
    cfg.hex = cfg.hex:gsub("^#", ""):upper()
    if not cfg.hex:match("^%x%x%x%x%x%x$") then cfg.hex = "FF0000" end
    if cfg.colorMode ~= "Team color" then cfg.colorMode = "Custom hex" end
    if cfg.hitLocation ~= "Hip / body" then cfg.hitLocation = "Head" end
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode(cfg)) end)
    end
    local function team(p)
        local status = p:FindFirstChild("Status")
        local value = status and status:FindFirstChild("Team")
        return value and value.Value or (not p.Neutral and p.Team or nil)
    end
    local function enemy(p)
        if p == player then return false end
        local ours, theirs = team(player), team(p)
        local noTeam = game:GetService("ReplicatedStorage"):FindFirstChild("NoTeam")
        return (noTeam and noTeam.Value == true) or ours == nil or theirs ~= ours
    end
    local function living(p)
        local char = p.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        return char and hum and hum.Health > 0 and not char:FindFirstChildOfClass("ForceField") and char or nil
    end
    hub.customPlayerESP = true
    hub.updateGame = function(self, seen)
        for _, p in Players:GetPlayers() do
            local char = enemy(p) and living(p)
            local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
            if head then
                local lines = {}
                if self.options.names then table.insert(lines, self:Name(p)) end
                if self.options.inventory then
                    local items = self:Inventory(p)
                    if items ~= "" then table.insert(lines, items) end
                end
                local color = p.Team and p.TeamColor.Color or Color3.fromRGB(255, 75, 75)
                self:Mark(char, head, table.concat(lines, "\n"), color,
                    self.options.players, #lines > 0, seen)
            end
        end
    end
    hub.playerTab:CreateText({text = "Arsenal: enemies only. Teammates are hidden; names and highlights use team colors."})
    local main = hub:CreateFunctionTab("Main", "crosshair")
    local status = main:CreateText({text = "Silent aim: off"})
    local getUps = getupvalues or (debug and debug.getupvalues)
    local setUp = setupvalue or (debug and debug.setupvalue)
    local attachments, attached, state, attachError = {}, false, nil, nil
    local metrics = {rays = 0, cameraReads = 0}
    local target
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local function choose(origin, range)
        local camera = workspace.CurrentCamera
        if not hub.alive or not cfg.enabled or not camera or not living(player) then return nil end
        local best, score = nil, cfg.radius
        params.FilterDescendantsInstances = {player.Character, camera}
        for _, p in Players:GetPlayers() do
            local char = enemy(p) and living(p)
            local head = char and (cfg.hitLocation == "Hip / body"
                and (char:FindFirstChild("LowerTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart"))
                or cfg.hitLocation == "Head" and char:FindFirstChild("Head"))
            if head then
                local point, visible = camera:WorldToViewportPoint(head.Position)
                local distance = (Vector2.new(point.X, point.Y) - camera.ViewportSize / 2).Magnitude
                local delta = head.Position - origin
                if visible and distance <= score and delta.Magnitude <= (range or math.huge) then
                    local hit = workspace:Raycast(origin, delta, params)
                    if not hit or hit.Instance:IsDescendantOf(char) then best, score = head, distance end
                end
            end
        end
        target = best
        return best
    end
    local cameraProxy = setmetatable({}, {
        __index = function(_, key)
            local camera = workspace.CurrentCamera
            if key == "CFrame" or key == "CoordinateFrame" then
                local cf = camera.CFrame
                local selected = choose(cf.Position)
                if selected then
                    metrics.cameraReads += 1
                    return CFrame.lookAt(cf.Position, selected.Position)
                end
                return cf
            end
            local value = camera[key]
            if type(value) == "function" then return function(_, ...) return value(camera, ...) end end
            return value
        end,
        __newindex = function(_, key, value) workspace.CurrentCamera[key] = value end,
    })
    local function detach()
        for _, record in attachments do
            pcall(function()
                if getUps(record.fn)[record.index] == record.proxy then setUp(record.fn, record.index, record.original) end
            end)
        end
        table.clear(attachments)
        attached = false
    end
    local function attach()
        if attached then return true end
        if type(getgc) ~= "function" or type(getUps) ~= "function" or type(setUp) ~= "function" then
            attachError = "Function inspection unavailable"; return false
        end
        local ok, err = pcall(function()
            for _, fn in getgc() do
                if type(fn) ~= "function" then continue end
                local sourceOk, source, name = pcall(function() return debug.info(fn, "s"), debug.info(fn, "n") end)
                if not sourceOk or not tostring(source):find("ReplicatedFirst.Client.Game.BulletsAndProjectiles", 1, true)
                    or (name ~= "firebullet" and name ~= "shootprojectile") then continue end
                for index, value in getUps(fn) do
                    local proxy
                    if typeof(value) == "Instance" and value:IsA("Camera") then
                        proxy = cameraProxy
                    elseif type(value) == "table" and type(rawget(value, "cast")) == "function"
                        and type(rawget(value, "gethitlist")) == "function" then
                        local originalCast = value.cast
                        proxy = setmetatable({cast = function(ray, ...)
                            if typeof(ray) == "Ray" then
                                local selected = choose(ray.Origin, ray.Direction.Magnitude)
                                if selected then
                                    local delta = selected.Position - ray.Origin
                                    if delta.Magnitude > 0.001 then
                                        ray = Ray.new(ray.Origin, delta.Unit * ray.Direction.Magnitude)
                                        metrics.rays += 1
                                    end
                                end
                            end
                            return originalCast(ray, ...)
                        end}, {__index = value})
                    elseif type(value) == "table" and type(rawget(value, "deployed")) == "boolean" then
                        state = value
                    end
                    if proxy then
                        table.insert(attachments, {fn = fn, index = index, original = value, proxy = proxy})
                        setUp(fn, index, proxy)
                    end
                end
            end
            assert(#attachments > 0, "Arsenal firing functions not found")
        end)
        if not ok then detach(); attachError = tostring(err); return false end
        attached = true; attachError = nil
        return true
    end
    main:CreateToggle({name = "Silent aim", value = cfg.enabled, callback = function(value)
        cfg.enabled = value
        if value and not attach() then cfg.enabled = false; hub:Notify(attachError) end
        if not value then detach() end
        save()
    end})
    main:CreateSlider({name = "Target circle radius", range = {25, 600}, increment = 5, value = cfg.radius,
        suffix = " px", callback = function(value) cfg.radius = value; save() end})
    main:CreateDropdown({name = "Hit location", options = {"Head", "Hip / body"}, value = cfg.hitLocation,
        callback = function(value) cfg.hitLocation = value; target = nil; save() end})
    local playerGui = player:WaitForChild("PlayerGui")
    local emoteObjects, blockingEmotes = {}, false
    local function isEmoteUI(object)
        return object:IsA("GuiObject") and (
            object.Name == "TauntMenu" and object.Parent and object.Parent.Name == "GUI"
            or object.Name == "Taunt" and (object:FindFirstAncestor("MobileLayout") or object:FindFirstAncestor("Mobile")))
    end
    local function enforceEmoteUI(object)
        if not blockingEmotes or not object.Parent then return end
        object.Visible = false
        object.Active = false
        object.Selectable = false
    end
    local function trackEmoteUI(object)
        if not isEmoteUI(object) then return end
        if not emoteObjects[object] then
            emoteObjects[object] = {Visible = object.Visible, Active = object.Active, Selectable = object.Selectable}
            for _, property in {"Visible", "Active", "Selectable"} do
                hub:Connect(object:GetPropertyChangedSignal(property), function() enforceEmoteUI(object) end)
            end
        end
        enforceEmoteUI(object)
    end
    local function restoreEmoteUI()
        blockingEmotes = false
        for object, properties in emoteObjects do
            if object.Parent then for key, value in properties do object[key] = value end end
        end
    end
    local function applyEmoteSetting()
        if not cfg.disableEmotes then restoreEmoteUI(); return end
        blockingEmotes = true
        for _, object in playerGui:GetDescendants() do trackEmoteUI(object) end
    end
    hub:Connect(playerGui.DescendantAdded, trackEmoteUI)
    main:CreateToggle({name = "Disable emote menu", value = cfg.disableEmotes, callback = function(value)
        cfg.disableEmotes = value; save(); applyEmoteSetting()
    end})
    applyEmoteSetting()
    main:CreateText({text = "Uses shared bullet and projectile firing paths. Projectile travel and special weapons need gameplay verification."})
    local circle = Instance.new("Frame")
    hub.gui.IgnoreGuiInset = true
    circle.Name = "ArsenalAimCircle"
    circle.AnchorPoint = Vector2.new(0.5, 0.5)
    circle.BackgroundTransparency = 1
    circle.Visible = false
    circle.Parent = hub.gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = circle
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Thickness = 1.5
    stroke.Parent = circle
    local skins = hub:CreateFunctionTab("Gun appearance", "paintbrush")
    local originals = {}
    local wireTextures, wireImage, wireError, logoLoading = {}, nil, nil, false
    local function clearWire()
        for _, textures in wireTextures do
            for _, texture in textures do texture:Destroy() end
        end
        table.clear(wireTextures)
    end
    local function wireContent()
        if hub.logoImage then return Content.fromObject(hub.logoImage) end
        if wireImage then return Content.fromObject(wireImage) end
        if wireError or logoLoading then return nil end
        logoLoading = true
        local ok, err = pcall(function()
            local pixels = game:HttpGet("https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/assets/logo.rgba")
            assert(#pixels == 96 * 140 * 4, "Invalid Saase logo texture")
            wireImage = game:GetService("AssetService"):CreateEditableImage({Size = Vector2.new(96, 140)})
            assert(wireImage, "Image memory unavailable")
            wireImage:WritePixelsBuffer(Vector2.zero, Vector2.new(96, 140), buffer.fromstring(pixels))
        end)
        logoLoading = false
        if not hub.alive then
            if wireImage then wireImage:Destroy(); wireImage = nil end
            return nil
        end
        if not ok then
            if wireImage then wireImage:Destroy(); wireImage = nil end
            wireError = tostring(err)
            hub:Notify("Saase grid unavailable: " .. wireError)
            return nil
        end
        return Content.fromObject(wireImage)
    end
    local function updateWire(part, color)
        local content = wireContent()
        if not content then return end
        local textures = wireTextures[part]
        if not textures then
            textures = {}
            wireTextures[part] = textures
            for _, face in Enum.NormalId:GetEnumItems() do
                local texture = Instance.new("Texture")
                texture.Name = "SaaseGrid"
                texture.Face = face
                texture.ColorMapContent = content
                texture.Parent = part
                table.insert(textures, texture)
            end
        end
        for _, texture in textures do
            texture.Color3 = color
            texture.Transparency = cfg.transparency
            texture.StudsPerTileU = cfg.wireScale
            texture.StudsPerTileV = cfg.wireScale * 140 / 96
        end
    end
    local function restore()
        clearWire()
        for object, properties in originals do
            pcall(function() for key, value in properties do object[key] = value end end)
        end
        table.clear(originals)
    end
    local function remember(object, key, value)
        local properties = originals[object]
        if not properties then properties = {}; originals[object] = properties end
        if properties[key] == nil then properties[key] = object[key] end
        object[key] = value
    end
    local excluded = {HumanoidRootPart = true, Joint = true, ["Left Arm"] = true, ["Right Arm"] = true,
        TeamColor = true, Flash = true, ["2Flash"] = true, Particles = true, Hitbox = true, Aim = true,
        AimPart = true, Camera = true}
    local function skinModel(model)
        if not model then return end
        for _, object in model:GetDescendants() do
            if object:FindFirstAncestor("CSSArms") then continue end
            if object:IsA("BasePart") and not excluded[object.Name] then
                -- Invisible helpers retain their original transparency.
                local original = originals[object]
                local transparency = original and original.Transparency or object.Transparency
                if transparency < 1 then
                    local color = cfg.colorMode == "Team color" and player.TeamColor.Color or Color3.fromHex(cfg.hex)
                    remember(object, "Color", cfg.wireframe and color:Lerp(Color3.new(), 0.9) or color)
                    remember(object, "Material", cfg.neon and Enum.Material.Neon or Enum.Material.SmoothPlastic)
                    remember(object, "Transparency", cfg.transparency)
                    if object:IsA("MeshPart") then remember(object, "TextureID", "") end
                    for _, texture in object:GetDescendants() do
                        if texture.Name == "SaaseGrid" and wireTextures[object] and table.find(wireTextures[object], texture) then continue end
                        if texture:IsA("SpecialMesh") then
                            remember(texture, "TextureId", "")
                            remember(texture, "VertexColor", Vector3.new(1, 1, 1))
                        elseif texture:IsA("Decal") or texture:IsA("Texture") then
                            remember(texture, "Transparency", 1)
                        elseif texture:IsA("SurfaceAppearance") then
                            -- Hide PBR maps reversibly so the selected color remains visible.
                            remember(texture, "Parent", nil)
                        end
                    end
                    if cfg.wireframe then updateWire(object, color) end
                end
            end
        end
    end
    local function refreshSkins()
        if not cfg.skins then restore(); return end
        if not cfg.wireframe then clearWire() end
        for part, textures in wireTextures do
            if not part:IsDescendantOf(workspace) then
                for _, texture in textures do texture:Destroy() end
                wireTextures[part] = nil
            end
        end
        for object in originals do if not object.Parent and not object:IsA("SurfaceAppearance") then originals[object] = nil end end
        local camera = workspace.CurrentCamera
        skinModel(camera and camera:FindFirstChild("Arms"))
        local char = player.Character
        if char then
            for _, object in char:GetChildren() do
                if object:IsA("Tool") or object:IsA("Model") and (object.Name == "Gun" or object.Name == "Weapon") then skinModel(object) end
            end
        end
    end
    skins:CreateToggle({name = "Custom gun appearance", value = cfg.skins, callback = function(value)
        cfg.skins = value; refreshSkins(); save()
    end})
    skins:CreateToggle({name = "Neon material", value = cfg.neon, callback = function(value)
        cfg.neon = value; refreshSkins(); save()
    end})
    skins:CreateToggle({name = "Saase grid", value = cfg.wireframe, callback = function(value)
        cfg.wireframe = value; refreshSkins(); save()
    end})
    skins:CreateSlider({name = "Saase grid size", range = {0.1, 2}, increment = 0.1, value = cfg.wireScale,
        suffix = " studs", callback = function(value) cfg.wireScale = value; refreshSkins(); save() end})
    skins:CreateDropdown({name = "Gun color mode", options = {"Custom hex", "Team color"}, value = cfg.colorMode,
        callback = function(value) cfg.colorMode = value; refreshSkins(); save() end})
    skins:CreateColorPicker({name = "Gun color", color = Color3.fromHex(cfg.hex), callback = function(value)
        cfg.hex = value:ToHex(); refreshSkins(); save()
    end})
    skins:CreateInput({name = "Hex color", value = "#" .. cfg.hex, placeholder = "#FF0000", callback = function(value)
        local hex = tostring(value):gsub("^#", ""):upper()
        if not hex:match("^%x%x%x%x%x%x$") then hub:Notify("Enter six hex digits, for example #FF0000"); return end
        cfg.hex = hex; refreshSkins(); save()
    end})
    skins:CreateSlider({name = "Gun transparency", range = {0, 100}, increment = 1,
        value = cfg.transparency * 100, suffix = "%", callback = function(value)
            cfg.transparency = value / 100; refreshSkins(); save()
        end})
    skins:CreateButton({name = "Transparent red neon preset", callback = function()
        cfg.skins = true; cfg.neon = true; cfg.hex = "FF0000"; cfg.transparency = 0.35; cfg.colorMode = "Custom hex"; cfg.wireframe = false
        refreshSkins(); save(); hub:Notify("Applied #FF0000 neon at 35% transparency")
    end})
    skins:CreateText({text = "Local appearance only. Applies to newly equipped gun models and restores originals when disabled."})
    local previousCleanup = hub.cleanupStuff
    hub.cleanupStuff = function()
        save(); detach(); restore(); restoreEmoteUI()
        if wireImage then wireImage:Destroy(); wireImage = nil end
        if previousCleanup then previousCleanup() end
    end
    local elapsed = 0
    hub:Connect(RunService.RenderStepped, function(dt)
        if not hub.alive then return end
        local camera = workspace.CurrentCamera
        circle.Visible = cfg.enabled and attached and camera ~= nil
        if camera then
            circle.Position = UDim2.fromOffset(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
            circle.Size = UDim2.fromOffset(cfg.radius * 2, cfg.radius * 2)
        end
        elapsed += dt
        if elapsed < 0.2 then return end
        elapsed = 0
        refreshSkins()
        local selected = cfg.enabled and camera and choose(camera.CFrame.Position)
        status:Set(not cfg.enabled and "Silent aim: off" or ("Silent aim: " .. (selected and selected.Parent.Name or "waiting for visible enemy")
            .. " | redirected rays: " .. metrics.rays))
    end)
    hub.arsenal = {config = cfg, metrics = metrics, attachments = attachments,
        refreshSkins = refreshSkins, attach = attach, detach = detach, enemy = enemy}
    hub:Update()
    refreshSkins()
    if cfg.enabled and not attach() then hub:Notify(attachError) end
    main:Select()
end
