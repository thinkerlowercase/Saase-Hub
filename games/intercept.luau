-- Project Intercept: one target for all owned, ready strike buildings.
return function(ui)
    local RS = game:GetService("ReplicatedStorage")
    local player = game:GetService("Players").LocalPlayer
    local Http = game:GetService("HttpService")
    local config = require(RS:WaitForChild("Missiles"):WaitForChild("Ballistics")).Config
    local remotes = RS:WaitForChild("LauncherRemote")
    local confirm = require(RS:WaitForChild("AttackConfirm"))
    local cfg = {rockets = true, missiles = true, drones = true, silos = false}
    local path = "Saase hub/" .. game.GameId .. ".intercept.json"
    pcall(function()
        local saved = Http:JSONDecode(readfile(path))
        for k, v in pairs(cfg) do if typeof(saved[k]) == typeof(v) then cfg[k] = saved[k] end end
    end)
    local target, picking, firing = nil, false, false
    local tab = ui:CreateFunctionTab("Main", "crosshair")
    local function notify(s) ui:Notify(s) end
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
        if picking or firing or not ui.alive then return end
        if not target then notify("Select a shared target first"); return end
        local list, point = units(), target
        if #list == 0 then notify("No ready weapons. Load ammunition first."); return end
        firing = true
        local function launch()
            if not ui.alive then firing = false; return end
            local ok, err = pcall(function()
                confirm.guard(confirm.victimAt(point), function()
                    if not ui.alive then return end
                    local sent = 0
                    for _, m in ipairs(list) do
                        if ready(m) then
                            local good, result = pcall(dispatch, m, point)
                            if good and result then sent += 1 elseif not good then warn("Saase strike: " .. tostring(result)) end
                        end
                    end
                    notify("Fire commands sent to " .. sent .. " weapons; server rules still apply")
                end)
            end)
            if not ok then notify("Strike failed: " .. tostring(err)) end
            task.delay(2, function() firing = false end)
        end
        local silo = false
        for _, m in ipairs(list) do if m.Name == "MissileSilo" then silo = true end end
        if silo then
            ui.window:Popup({title = "Launch including missile silos?", content = "This salvo includes loaded missile silos.",
                options = {{text = "Launch", callback = launch}, {text = "Cancel", callback = function() firing = false end}}})
        else launch() end
    end
    tab:CreateButton({name = "Select shared target", callback = function()
        if picking or firing then return end
        local pick = player.PlayerScripts:FindFirstChild("ReconPick")
        local root, origin = folder(), nil
        if root then for _, m in ipairs(root:GetChildren()) do
            if m:GetAttribute("OwnerUserId") == player.UserId and category(m) then origin = m:GetPivot().Position; break end
        end end
        if not pick or not origin then notify("Target planner or owned weapon unavailable"); return end
        picking = true
        local ok, point = pcall(function() return pick:Invoke({from = origin, title = "SAASE HUB / SHARED TARGET", banner = "ALL WEAPONS TARGET SET"}) end)
        picking = false
        if ok and typeof(point) == "Vector3" and ui.alive then
            target = point
            notify(string.format("Shared target: %.0f, %.0f, %.0f", point.X, point.Y, point.Z))
        elseif not ok then notify("Target planner failed: " .. tostring(point)) end
    end})
    tab:CreateButton({name = "Fire all ready weapons at target", callback = fire})
    tab:CreateButton({name = "Check ready weapons", callback = function() notify(tostring(#units()) .. " weapons ready") end})
    tab:CreateButton({name = "Clear shared target", callback = function() target = nil; notify("Shared target cleared") end})
    for _, entry in ipairs({{"rockets", "Include rocket launchers"}, {"missiles", "Include missile launchers"},
        {"drones", "Include drone pads and racks"}, {"silos", "Include missile silos"}}) do
        local key = entry[1]
        tab:CreateToggle({name = entry[2], value = cfg[key], callback = function(v)
            cfg[key] = v
            pcall(function() writefile(path, Http:JSONEncode(cfg)) end)
        end})
    end
    ui.intercept = {Ready = units, Fire = fire}
    tab:Select()
end