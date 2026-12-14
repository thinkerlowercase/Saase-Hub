-- Project Intercept: one target for all owned, ready strike buildings.
return function(ui)
    local RS = game:GetService("ReplicatedStorage")
    local player = game:GetService("Players").LocalPlayer
    local Http = game:GetService("HttpService")
    local config = require(RS:WaitForChild("Missiles"):WaitForChild("Ballistics")).Config
    local remotes = RS:WaitForChild("LauncherRemote")
    local confirm = require(RS:WaitForChild("AttackConfirm"))
    local cfg = {rockets = true, missiles = true, drones = true, silos = false, tight = true}
    local path = "Saase hub/" .. game.GameId .. ".intercept.json"
    pcall(function()
        local saved = Http:JSONDecode(readfile(path))
        for k, v in pairs(cfg) do if typeof(saved[k]) == typeof(v) then cfg[k] = saved[k] end end
    end)
    local target, picking, firing = nil, false, false
    local pickVersion = 0
    local tab = ui:CreateFunctionTab("Main", "crosshair")
    local weaponsTab = ui:CreateFunctionTab("Weapons", "rocket")
    local placementTab = ui:CreateFunctionTab("Placement", "blocks")
    local function notify(s) ui:Notify(s) end
    local function save() pcall(function() writefile(path, Http:JSONEncode(cfg)) end) end
    local placement = require(RS:WaitForChild("Placement"))
    local originalCheck = placement.check
    local candidate, lastSearch, lastItem = nil, 0, nil
    local marker = Instance.new("Part")
    marker.Name = "SaaseTightPlacement"
    marker.Anchored = true
    marker.CanCollide = false; marker.CanTouch = false; marker.CanQuery = false
    marker.Transparency = 1
    marker.Parent = workspace
    local outline = Instance.new("SelectionBox")
    outline.Adornee = marker; outline.Color3 = Color3.fromRGB(70, 235, 190)
    outline.SurfaceTransparency = 1; outline.LineThickness = 0.1
    outline.Visible = false; outline.Parent = marker
    local function nearestSpot(rect, center, buildings)
        if originalCheck(rect, center, buildings) then return table.clone(rect) end
        local choices = {}
        local function add(x, z)
            local r = table.clone(rect); r.x = x; r.z = z
            local dist = (x - rect.x)^2 + (z - rect.z)^2
            if dist <= 96^2 then choices[#choices + 1] = {rect = r, distance = dist} end
        end
        for _, building in ipairs(buildings) do
            local b = placement.rectOf(building)
            if b and not building:GetAttribute("Destroyed") then
                for _, yaw in ipairs({rect.yaw, b.yaw}) do
                    for _, angle in ipairs({yaw, yaw + math.pi / 2}) do
                        local ax, az = math.cos(angle), -math.sin(angle)
                        local function extent(r)
                            local dx, dz = math.cos(r.yaw), -math.sin(r.yaw)
                            return math.abs(ax*dx + az*dz)*r.w/2 + math.abs(-ax*dz + az*dx)*r.d/2
                        end
                        local separation = extent(rect) + extent(b) + placement.GAP + 0.15
                        local projection = (rect.x-b.x)*ax + (rect.z-b.z)*az
                        for _, sign in ipairs({-1, 1}) do
                            local delta = sign*separation - projection
                            add(rect.x+ax*delta, rect.z+az*delta)
                        end
                    end
                end
            end
        end
        -- Nearby corners and multiple blockers may require movement along two axes.
        for radius = 4, 96, 4 do
            for i = 0, 15 do
                local a = i * math.pi / 8
                add(rect.x + math.cos(a)*radius, rect.z + math.sin(a)*radius)
            end
        end
        table.sort(choices, function(a,b) return a.distance < b.distance end)
        for _, entry in ipairs(choices) do
            if originalCheck(entry.rect, center, buildings) then return entry.rect end
        end
    end
    local function tightCheck(rect, center, buildings)
        local item = player:GetAttribute("Placing")
        if ui.alive and cfg.tight and item then
            if item ~= lastItem or os.clock() - lastSearch >= 0.15 then
                lastSearch = os.clock(); lastItem = item
                candidate = nearestSpot(rect, center, buildings)
                if candidate then
                    marker.Size = Vector3.new(candidate.w, 0.1, candidate.d)
                    marker.CFrame = CFrame.new(candidate.x, 0.2, candidate.z) * CFrame.Angles(0, candidate.yaw, 0)
                end
                outline.Visible = candidate ~= nil
            end
        else candidate = nil; outline.Visible = false end
        return originalCheck(rect, center, buildings)
    end
    local placementOk, placementError = pcall(function() placement.check = tightCheck end)
    if not placementOk then notify("Placement toggle unavailable: " .. tostring(placementError)) end
    local previousCleanup = ui.cleanupStuff
    ui.cleanupStuff = function()
        pickVersion += 1
        if placement.check == tightCheck then placement.check = originalCheck end
        marker:Destroy()
        if previousCleanup then previousCleanup() end
    end
    table.insert(ui.connections, remotes.Strike.OnClientEvent:Connect(function(kind, message)
        if ui.alive and kind == "Notice" then notify(tostring(message)) end
    end))
    local function folder()
        local map = workspace:FindFirstChild("OilPlacementMap")
        return map and map:FindFirstChild("PlacedDrills")
    end
    local function category(m)
        if config.singleLaunchers[m.Name] then return m.Name == "MissileSilo" and "silos" or "missiles" end
        if m.Name == "DronePad" or m.Name == "DroneRack4" or m.Name == "DroneRack8" then return "drones" end
        if typeof(m:GetAttribute("Tubes")) == "string" and m:GetAttribute("Capacity") then return "rockets" end
    end
    local function ready(m)
        if not m.Parent or m:GetAttribute("OwnerUserId") ~= player.UserId
            or m:GetAttribute("Destroyed") or m:GetAttribute("Busy") then return false end
        local kind = category(m)
        if not kind or not cfg[kind] then return false end
        if kind == "rockets" then return (m:GetAttribute("Loaded") or 0) > 0 end
        if kind == "missiles" or kind == "silos" then
            local loaded = m:GetAttribute("Loaded")
            return typeof(loaded) == "string" and loaded ~= ""
        end
        if m.Name ~= "DronePad" then return (m:GetAttribute("Drones") or 0) > 0 end
        local spec = config.drones[m:GetAttribute("DroneType") or "Shahed136"]
        return spec and (player:GetAttribute((spec.inventory:gsub("^%l", string.upper))) or 0) > 0
    end
    local function units()
        local list, root = {}, folder()
        if root then for _, m in ipairs(root:GetChildren()) do if ready(m) then list[#list + 1] = m end end end
        return list
    end
    local function dispatch(m, point)
        local kind = category(m)
        if kind == "rockets" then
            if m:GetAttribute("IndividualTargets") or (player:GetAttribute("ResFireControl") or 0) >= 1 then
                local shots, tubes = {}, m:GetAttribute("Tubes") or ""
                for i = 1, #tubes do if tubes:sub(i, i) ~= "-" then shots[#shots + 1] = {i, point} end end
                if #shots == 0 then return false end
                remotes.Command:FireServer("FireTargets", m, shots)
            else remotes.Command:FireServer("Fire", m, point, "all") end
        elseif kind == "missiles" or kind == "silos" then remotes.Strike:FireServer("Fire", m, point)
        elseif m.Name == "DronePad" then remotes.Strike:FireServer("Launch", m, point)
        else remotes.Strike:FireServer("RackLaunch", m, point, 12) end
        return true
    end
    local function fire()
        if not ui.alive then return end
        if picking then notify("Finish or cancel target selection first"); return end
        if firing then notify("Salvo is already in progress"); return end
        if not target then notify("Select a shared target first"); return end
        local list, point = units(), target
        if #list == 0 then notify("No ready weapons. Load ammunition first."); return end
        if player:GetAttribute("AtWar") ~= true then
            notify("Not at war. Declare war through the game's War Room (G), then fire again.")
            return
        end
        local character = player.Character
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")
        if not rootPart then notify("Character unavailable"); return end
        local nearby, far = {}, 0
        for _, m in ipairs(list) do
            if (rootPart.Position - m:GetPivot().Position).Magnitude <= 48 then nearby[#nearby + 1] = m
            else far += 1 end
        end
        if #nearby == 0 then notify("Stand closer to your weapons (within 48 studs), then fire again"); return end
        list = nearby
        if far > 0 then notify(tostring(far) .. " distant weapons will be skipped; stand within 48 studs") end
        local function launch()
            if not ui.alive or firing then return end
            local ok, err = pcall(function()
                if confirm.isOpen and confirm.isOpen() then notify("Finish the game's attack confirmation first"); return end
                confirm.guard(confirm.victimAt(point), function()
                    if not ui.alive or firing then return end
                    firing = true
                    local sent = 0
                    local observed = {}
                    for _, m in ipairs(list) do
                        if ready(m) and rootPart.Parent and (rootPart.Position - m:GetPivot().Position).Magnitude <= 48 then
                            local before = {m:GetAttribute("Loaded"), m:GetAttribute("Drones"), m:GetAttribute("Rounds")}
                            local good, result = pcall(dispatch, m, point)
                            if good and result then
                                sent += 1
                                observed[#observed + 1] = {model = m, before = before}
                            elseif not good then warn("Saase strike: " .. tostring(result)) end
                        end
                    end
                    notify("Sent salvo to " .. sent .. " nearby weapons; checking launches")
                    task.spawn(function()
                        local changed, deadline = {}, os.clock() + 4
                        repeat
                            for _, entry in ipairs(observed) do
                                local m, b = entry.model, entry.before
                                if not m.Parent or m:GetAttribute("Busy") or m:GetAttribute("Loaded") ~= b[1]
                                    or m:GetAttribute("Drones") ~= b[2] or m:GetAttribute("Rounds") ~= b[3] then changed[m] = true end
                            end
                            task.wait(0.1)
                        until not ui.alive or os.clock() >= deadline
                        firing = false
                        if ui.alive then
                            local count = 0
                            for _ in pairs(changed) do count += 1 end
                            notify(count .. "/" .. sent .. " weapons showed ammo/busy changes"
                                .. (count == 0 and "; no launch confirmed. Check war, shields, range and game messages." or ""))
                        end
                    end)
                end)
            end)
            if not ok then firing = false; notify("Strike failed: " .. tostring(err)) end
        end
        local silo = false
        for _, m in ipairs(list) do if m.Name == "MissileSilo" then silo = true end end
        if silo then
            ui.window:Popup({title = "Launch including missile silos?", content = "This salvo includes loaded missile silos.",
                options = {{text = "Launch", callback = launch}, {text = "Cancel", callback = function() firing = false end}}})
        else task.spawn(launch) end
    end
    tab:CreateSection({name = "Target"})
    tab:CreateButton({name = "Select shared target", callback = function()
        if picking then notify("Target selection is open. Finish it or use Cancel target selection."); return end
        if firing then notify("Wait for the current salvo"); return end
        local pick = player.PlayerScripts:FindFirstChild("ReconPick")
        local root, origin = folder(), nil
        if root then for _, m in ipairs(root:GetChildren()) do
            if m:GetAttribute("OwnerUserId") == player.UserId and category(m) then origin = m:GetPivot().Position; break end
        end end
        if not pick or not origin then notify("Target planner or owned weapon unavailable"); return end
        picking = true
        pickVersion += 1
        local version = pickVersion
        task.spawn(function()
            local ok, point = pcall(function() return pick:Invoke({from = origin, title = "SAASE HUB / SHARED TARGET", banner = "ALL WEAPONS TARGET SET"}) end)
            if version ~= pickVersion or not ui.alive then return end
            picking = false
            if ok and typeof(point) == "Vector3" then
                target = point
                notify(string.format("Shared target: %.0f, %.0f, %.0f", point.X, point.Y, point.Z))
            elseif not ok then notify("Target planner failed: " .. tostring(point))
            else notify("No target selected; close any open game planner and try again") end
        end)
        task.delay(90, function()
            if picking and version == pickVersion then
                pickVersion += 1; picking = false
                notify("Target selection timed out. Close the game planner before retrying.")
            end
        end)
    end})
    tab:CreateButton({name = "Cancel target selection", callback = function()
        pickVersion += 1; picking = false
        notify("Selection cancelled. Close the game's planner with Escape if it is still open.")
    end})
    tab:CreateButton({name = "Clear shared target", callback = function() target = nil; notify("Shared target cleared") end})
    tab:CreateSection({name = "Salvo"})
    tab:CreateButton({name = "Fire all ready weapons", callback = fire})
    tab:CreateButton({name = "Check ready weapons", callback = function() notify(tostring(#units()) .. " weapons ready") end})
    weaponsTab:CreateSection({name = "Include in salvo"})
    for _, entry in ipairs({{"rockets", "Rocket launchers"}, {"missiles", "Missile launchers"},
        {"drones", "Drone pads and racks"}, {"silos", "Missile silos"}}) do
        local key = entry[1]
        weaponsTab:CreateToggle({name = entry[2], value = cfg[key], callback = function(v)
            cfg[key] = v
            save()
        end})
    end
    placementTab:CreateSection({name = "Building"})
    placementTab:CreateToggle({name = "Tight placement", value = cfg.tight, callback = function(v)
        cfg.tight = v; candidate = nil; outline.Visible = false; lastSearch = 0; save()
        if v and not placementOk then notify("Client placement check could not be changed") end
    end})
    local lastPlaced = 0
    local function placeTight()
        local item = player:GetAttribute("Placing")
        if not cfg.tight or not item or not candidate or item ~= lastItem then
            notify("Start placing a building and aim near another one first"); return
        end
        if os.clock() - lastPlaced < 0.5 then return end
        local map = workspace:FindFirstChild("OilPlacementMap")
        local buildings = map and map:FindFirstChild("PlacedDrills")
        if not buildings or not originalCheck(candidate, placement.baseCenter(player), buildings:GetChildren()) then
            candidate = nil; outline.Visible = false; notify("Spot changed; aim again"); return
        end
        lastPlaced = os.clock()
        RS.OilGridRemote.Command:FireServer("PlaceItem", item, candidate.x, candidate.z, candidate.yaw)
        candidate = nil; outline.Visible = false; lastSearch = 0
    end
    placementTab:CreateButton({name = "Place at tight spot (T)", callback = placeTight})
    table.insert(ui.connections, game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode == Enum.KeyCode.T and not game:GetService("UserInputService"):GetFocusedTextBox() then placeTight() end
    end))
    table.insert(ui.connections, player:GetAttributeChangedSignal("Placing"):Connect(function()
        candidate = nil; outline.Visible = false; lastSearch = 0
    end))
    save()
    ui.intercept = {Ready = units, Fire = fire, NearestSpot = nearestSpot}
    tab:Select()
end