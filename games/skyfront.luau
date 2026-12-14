-- Skyfront: Military Flight Sim. Read-only overlays for replicated contacts.
return function(ui)
    local Players = game:GetService("Players")
    local Http = game:GetService("HttpService")
    local player = Players.LocalPlayer
    local cfg = {aircraft = true, ai = true, threats = true, ground = true, missiles = true,
        outlines = true, labels = true, distance = 20000}
    local path = "Saase hub/" .. game.GameId .. ".skyfront.json"
    pcall(function()
        local saved = Http:JSONDecode(readfile(path))
        for k, v in cfg do if typeof(saved[k]) == typeof(v) then cfg[k] = saved[k] end end
    end)
    cfg.distance = math.clamp(cfg.distance, 100, 100000)
    local function save() pcall(function() writefile(path, Http:JSONEncode(cfg)) end) end
    local tab = ui:CreateFunctionTab("Aircraft ESP", "plane")
    for _, entry in ipairs({{"aircraft", "Enemy aircraft ESP"}, {"ai", "Hostile AI aircraft ESP"},
        {"threats", "Threat details"}, {"ground", "Ground defense ESP"}, {"missiles", "Missile ESP"},
        {"outlines", "Contact outlines"}, {"labels", "Contact labels"}}) do
        local key = entry[1]
        tab:CreateToggle({name = entry[2], value = cfg[key], callback = function(v) cfg[key] = v; save() end})
    end
    tab:CreateSlider({name = "Contact distance", range = {100, 100000}, increment = 100,
        value = cfg.distance, suffix = " studs", callback = function(v) cfg.distance = v; save() end})
    tab:CreateText({text = "Red: enemy pilots | Orange: hostile AI | Yellow: defenses | Pink: missiles\nMissiles show owner, not a confirmed incoming target."})
    local colors = {aircraft = Color3.fromRGB(255, 85, 85), ai = Color3.fromRGB(255, 155, 55),
        ground = Color3.fromRGB(255, 220, 65), missiles = Color3.fromRGB(255, 100, 220)}
    local parts = setmetatable({}, {__mode = "kv"})
    local function partOf(model)
        if model:IsA("BasePart") then return model end
        local cached = parts[model]
        if cached and cached:IsDescendantOf(model) then return cached end
        local part = model.PrimaryPart or model:FindFirstChild("DroneCore")
            or model:FindFirstChild("GroundMissileTarget", true) or model:FindFirstChildWhichIsA("BasePart", true)
        if part and part:IsA("BasePart") then parts[model] = part; return part end
    end
    local function alive(model)
        return not (model:GetAttribute("Destroyed") or model:GetAttribute("CombatKilled")
            or model:GetAttribute("Crashed") or model:GetAttribute("Ejected"))
            and (tonumber(model:GetAttribute("CombatHealth")) or 1) > 0
    end
    local function teamOf(obj)
        return obj:GetAttribute("CombatTeam") or obj:GetAttribute("AirbaseDefenseTeam") or obj:GetAttribute("Team")
    end
    local function ownerOf(model)
        local id = model:GetAttribute("CombatOwnerId") or model:GetAttribute("CombatPilotUserId") or model:GetAttribute("Pilot") or model:GetAttribute("Owner")
        return typeof(id) == "number" and Players:GetPlayerByUserId(id) or nil, id
    end
    local function details(model)
        local lines = {}
        local hp = model:GetAttribute("CombatHealth")
        if typeof(hp) == "number" then
            local max = model:GetAttribute("CombatMaxHealth") or 100
            table.insert(lines, string.format("HP %.0f/%.0f", hp, max))
        end
        if cfg.threats then
            local ammo = model:GetAttribute("Ammo")
            local flares = model:GetAttribute("Flares") or model:GetAttribute("CombatFlares")
            if ammo ~= nil then table.insert(lines, "Ammo " .. tostring(ammo)) end
            if flares ~= nil then table.insert(lines, "Flares " .. tostring(flares)) end
            local zones = {}
            for _, key in ipairs({"EngineL", "EngineR", "LeftWing", "RightWing", "Fuselage"}) do
                local hpZone = model:GetAttribute("HP_" .. key)
                if typeof(hpZone) == "number" then table.insert(zones, key .. " " .. math.floor(hpZone)) end
            end
            if #zones > 0 then table.insert(lines, table.concat(zones, " / ")) end
        end
        return table.concat(lines, " | ")
    end
    local function mark(self, model, title, kind, seen, extra)
        local part = partOf(model)
        local camera = workspace.CurrentCamera
        if not part or not camera then return end
        local distance = (camera.CFrame.Position - part.Position).Magnitude
        if distance > cfg.distance then return end
        local text = title .. string.format("\n%.0f studs", distance)
        if extra and extra ~= "" then text ..= "\n" .. extra end
        -- Use a separate range from the shared player ESP controls.
        local previous = self.options.distance
        self.options.distance = cfg.distance
        self:Mark(model, part, text, colors[kind], cfg.outlines, cfg.labels, seen)
        self.options.distance = previous
        local label = self.marks[model]
        if label then label.billboard.Size = UDim2.fromOffset(470, 140) end
    end
    ui.updateGame = function(self, seen)
        local ownTeam = teamOf(player) or (player.Team and player.Team.Name)
        for _, name in ipairs({"Jets", "Planes", "TrainingDrones"}) do
            local folder = workspace:FindFirstChild(name)
            if folder then for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") and alive(model) then
                    local owner, id = ownerOf(model)
                    local team = teamOf(model) or (owner and teamOf(owner))
                    local ai = model:GetAttribute("IsAIPlane") == true or model:GetAttribute("OperationEnemy") == true or team == "Drones"
                    local enemy = ownTeam and (team == "Blue" or team == "Red") and team ~= ownTeam
                    if id ~= player.UserId and ((ai and cfg.ai and model:GetAttribute("Friendly") ~= true) or (not ai and enemy and cfg.aircraft)) then
                        local aircraft = model:GetAttribute("AircraftType") or model:GetAttribute("ManualAircraft") or model.Name
                        local pilot = owner and self:Name(owner) or model:GetAttribute("Label") or model:GetAttribute("DisplayName") or "AI"
                        mark(self, model, tostring(aircraft) .. " | " .. pilot, ai and "ai" or "aircraft", seen, details(model))
                    end
                end
            end end
        end
        if cfg.ground then
            for _, name in ipairs({"RocketTurrets", "Minigun"}) do
                local folder = workspace:FindFirstChild(name)
                if folder then for _, model in ipairs(folder:GetChildren()) do
                    local team = teamOf(model)
                    if model:IsA("Model") and alive(model) and model:GetAttribute("Disabled") ~= true
                        and model:GetAttribute("Friendly") ~= true and (not team or team ~= ownTeam)
                        and (model:GetAttribute("CombatSiteId") or team == "Red" or team == "Blue") then
                        mark(self, model, tostring(model:GetAttribute("DisplayName") or model.Name), "ground", seen, details(model))
                    end
                end end
            end
        end
        if cfg.missiles then
            local folder = workspace:FindFirstChild("JetMissiles")
            if folder then for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") or model:IsA("BasePart") then
                    local owner, id = ownerOf(model)
                    local ownerName = owner and self:Name(owner) or (id and tostring(id) or "Unknown")
                    mark(self, model, tostring(model:GetAttribute("Munition") or model.Name) .. " | " .. ownerName,
                        "missiles", seen, nil)
                end
            end end
        end
    end
end

