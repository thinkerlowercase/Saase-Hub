-- PlaneNG collectible highlights, using the client's live sky target state.
return function(hub)
    local HttpService = game:GetService("HttpService")
    local cfg = {collectibles = true, mode = "Both", autoBuy = false, autoClaim = true, crashHeight = 5000, autoCrash = false}
    local path = "Saase hub/" .. tostring(game.GameId) .. ".planeng.json"
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        for key, default in cfg do
            if type(saved[key]) == type(default) then cfg[key] = saved[key] end
        end
        if saved.collectibles == nil then
            cfg.collectibles = saved.balloons ~= false or saved.presents ~= false
            cfg.mode = saved.labels == false and "Highlights" or "Both"
        end
    end)
    if not table.find({"Highlights", "Names", "Both"}, cfg.mode) then cfg.mode = "Both" end
    if cfg.crashHeight ~= cfg.crashHeight then cfg.crashHeight = 5000 end
    cfg.crashHeight = math.clamp(cfg.crashHeight, 1000, 15000)
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode(cfg)) end)
    end
    local tab = hub:CreateFunctionTab("Main", "plane")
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
    tab:CreateSection({name = "Auto rewards & planes"})
    toggle("Auto buy next plane", "autoBuy")
    local buyStatus = tab:CreateText({text = "Auto buy: off"})
    toggle("Auto claim rewards", "autoClaim")
    local rewardStatus = tab:CreateText({text = "Rewards: loading"})
    tab:CreateText({text = "Daily, missions & crash index. Xmas rewards are automatic."})
    tab:CreateSection({name = "Ocean crash"})
    toggle("Auto respawn & crash", "autoCrash")
    local autoStatus = tab:CreateText({text = "Auto crash: off"})
    tab:CreateText({text = "Respawns your equipped plane, dives, then repeats after the reward."})
    local crashStatus
    local crashBusy = false
    local crashRewards = 0
    local autoCycle = {phase = "off", completed = 0}
    local function oceanDivePose(craft, target, seaLevel)
        local rotation = CFrame.lookAt(Vector3.zero, Vector3.new(0, -1, 0), Vector3.zAxis)
        local lowest = 0
        for _, section in pairs(craft.sections) do
            for i = 1, #section.rest, 4 do
                local point = rotation:PointToWorldSpace(Vector3.new(section.rest[i], section.rest[i + 1], section.rest[i + 2]))
                lowest = math.min(lowest, point.Y - section.rest[i + 3])
            end
        end
        -- Measure the selected height from the lowest part of the plane.
        return CFrame.new(target.X, seaLevel + cfg.crashHeight - lowest, target.Z) * rotation
    end
    local function findOcean(ground, origin, half)
        local function openOcean(x, z)
            -- Require a broad patch at sea level, inside the actual terrain map.
            -- Rivers fail the surrounding samples; the elevated lake fails the height check.
            if math.abs(x) + 1500 >= half or math.abs(z) + 1500 >= half then return false end
            for dx = -1500, 1500, 500 do
                for dz = -1500, 1500, 500 do
                    if not ground.IsWater(x + dx, z + dz)
                        or ground.Height(x + dx, z + dz) > ground.SeaLevel + 0.5 then return false end
                end
            end
            return true
        end
        if openOcean(origin.X, origin.Z) then
            return Vector3.new(origin.X, ground.SeaLevel + 12, origin.Z)
        end
        for ring = 1, 48 do
            for step = 0, 63 do
                local angle = step * math.pi * 2 / 64
                local x, z = origin.X + math.cos(angle) * ring * 750, origin.Z + math.sin(angle) * ring * 750
                if openOcean(x, z) then return Vector3.new(x, ground.SeaLevel + 12, z) end
            end
        end
    end
    local function crashIntoWater()
        if crashBusy then return end
        crashBusy = true
        local ok, err = pcall(function()
            local root = game.ReplicatedStorage:FindFirstChild("PlaneNG")
            assert(root and root:FindFirstChild("Client"), "Game is still loading")
            local pilot = require(root.Client.Pilot)
            local flight = pilot.Current()
            assert(flight and not flight.ended and flight.C and not flight.C.crashed,
                "Launch an intact plane first")
            local craft = flight.C
            local body = craft.bodies[craft.mainBody]
            assert(body and typeof(body.cf) == "CFrame", "Plane position unavailable")
            local ground = require(root.World.Ground)
            local origin = body.cf.Position
            local data = require(root.World.GroundData)
            local target = findOcean(ground, origin, data.HALF)
            assert(target, "No open ocean found")
            assert(hub.alive and pilot.Current() == flight and not flight.ended, "Flight has ended")
            local pose = oceanDivePose(craft, target, ground.SeaLevel)
            local transform = pose * body.cf:Inverse()
            local debris = require(root.Sim.Debris)
            require(root.Client.Controls).Reset({
                throttle = 1, gear = craft.gearLever, flaps = craft.flaps, lights = craft.lights
            })
            craft.throttle = 1
            for _, piece in pairs(craft.bodies) do
                local cf = transform * piece.cf
                local center = cf:PointToWorldSpace(Vector3.new(piece.cx, piece.cy, piece.cz))
                local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
                local qw, qx, qy, qz = debris.MatToQuat(r00, r01, r02, r10, r11, r12, r20, r21, r22)
                piece.px, piece.py, piece.pz = center.X, center.Y, center.Z
                piece.ox, piece.oy, piece.oz = center.X, center.Y, center.Z
                piece.qw, piece.qx, piece.qy, piece.qz = qw, qx, qy, qz
                piece.oqw, piece.oqx, piece.oqy, piece.oqz = qw, qx, qy, qz
                piece.r00, piece.r01, piece.r02 = r00, r01, r02
                piece.r10, piece.r11, piece.r12 = r10, r11, r12
                piece.r20, piece.r21, piece.r22 = r20, r21, r22
                piece.cf = cf
                piece.wx, piece.wy, piece.wz = 0, 0, 0
                piece.lx, piece.ly, piece.lz = 0, 0, 0
                piece.omega = Vector3.zero
                piece.vx, piece.vy, piece.vz = 0, -500, 0
                piece.vel = Vector3.new(0, -500, 0)
                piece.asleep, piece.still = false, 0
            end
            crashStatus:Set("Diving at full throttle")
        end)
        if not ok and hub.alive then
            crashStatus:Set("Crash: " .. tostring(err):gsub("^.-:%d+: ", ""))
        end
        task.delay(3, function() crashBusy = false end)
        return ok, err
    end
    tab:CreateButton({name = "Crash now", callback = crashIntoWater})
    tab:CreateSlider({name = "Ocean dive height", range = {1000, 15000}, increment = 500,
        value = cfg.crashHeight, suffix = " studs", callback = function(value)
            cfg.crashHeight = value
            save()
        end})
    crashStatus = tab:CreateText({text = "Ready when your plane is spawned"})
    task.spawn(function()
        local remotes = game.ReplicatedStorage:WaitForChild("PlaneNGRemotes", 30)
        local payout = remotes and remotes:WaitForChild("CrashPay", 30)
        if payout and hub.alive then
            hub:Connect(payout.OnClientEvent, function(reward)
                if type(reward) ~= "table" then return end
                crashRewards += 1
                local amount = tonumber(reward.total)
                crashStatus:Set(amount and ("Crash reward received: $" .. math.floor(amount))
                    or "Crash reward received")
            end)
        end
    end)
    task.spawn(function()
        local pilot, state
        local flight, previous, baselineCrashes, baselineRewards
        local deadline, nextAction = 0, 0
        local function setPhase(phase, text)
            autoCycle.phase = phase
            autoStatus:Set("Auto crash: " .. text)
        end
        while hub.alive do
            if not cfg.autoCrash then
                autoCycle.phase = "off"
                autoStatus:Set("Auto crash: off")
            else
                local ok = pcall(function()
                    if not pilot then
                        local root = game.ReplicatedStorage:FindFirstChild("PlaneNG")
                        if not root or not root:FindFirstChild("Client") then return end
                        pilot = require(root.Client.Pilot)
                        state = require(root.Client.State)
                    end
                    if not hub.alive or not cfg.autoCrash then return end
                    local now = os.clock()
                    local phase = autoCycle.phase
                    if phase == "off" or (phase == "cooldown" and now >= nextAction) then
                        if not state.Profile then return end
                        previous = pilot.Current()
                        setPhase("spawning", "respawning plane")
                        local root = game.ReplicatedStorage.PlaneNG
                        local manifest = root.Aircraft:FindFirstChild(state.Profile.Equipped)
                        assert(manifest, "Plane is unavailable")
                        require(manifest)
                        if not hub.alive or not cfg.autoCrash then return end
                        deadline = os.clock() + 30
                        local getIdentity = getthreadidentity or getidentity
                        local setIdentity = setthreadidentity or setidentity
                        local identity = getIdentity and getIdentity()
                        if setIdentity then setIdentity(2) end
                        local deployed, deployError = pcall(pilot.Deploy, state.Profile.Equipped)
                        if setIdentity and identity then setIdentity(identity) end
                        if not deployed then error(deployError) end
                    elseif phase == "spawning" then
                        local current = pilot.Current()
                        if current and current ~= previous and not current.ended then
                            flight = current
                            nextAction = now
                            setPhase("ready", "getting ready")
                        elseif now >= deadline then
                            setPhase("paused", "couldn't respawn — switch off and on to retry")
                        end
                    elseif phase == "ready" and now >= nextAction then
                        if pilot.Current() ~= flight or flight.ended then
                            setPhase("paused", "plane changed — switch off and on to retry")
                            return
                        end
                        baselineCrashes = state.Profile.Stats and state.Profile.Stats.crashes or 0
                        baselineRewards = crashRewards
                        local started = crashIntoWater()
                        if started then
                            deadline = now + 180
                            setPhase("diving", "diving")
                        elseif started == false then
                            setPhase("paused", "couldn't dive — switch off and on to retry")
                        end
                    elseif phase == "diving" then
                        local crashes = state.Profile and state.Profile.Stats and state.Profile.Stats.crashes or 0
                        local paid = crashRewards > baselineRewards or crashes > baselineCrashes
                        if flight.ended and paid then
                            autoCycle.completed += 1
                            nextAction = now
                            setPhase("cooldown", autoCycle.completed .. " crashes done — restarting")
                        elseif now >= deadline then
                            setPhase("paused", "still waiting for the crash reward — switch off and on to retry")
                        elseif flight.ended then
                            autoStatus:Set("Auto crash: waiting for reward")
                        end
                    end
                end)
                if not ok and hub.alive then setPhase("paused", "couldn't continue — switch off and on to retry") end
            end
            task.wait(cfg.autoCrash and 0.1 or 0.5)
        end
    end)
    tab:CreateSection({name = "Balloon & present ESP"})
    toggle("Balloon and present ESP", "collectibles")
    tab:CreateDropdown({name = "Show as", options = {"Highlights", "Names", "Both"},
        value = cfg.mode, callback = function(value)
            if type(value) == "table" then value = value[1] end
            if table.find({"Highlights", "Names", "Both"}, value) then
                cfg.mode = value
                save()
                hub:Update()
            end
        end})
    local status = tab:CreateText({text = "Collectibles: waiting for the game"})
    local sky
    local shopState, planeConfig, shopRemote
    local function readyRewards(profile, config, missionsUnlocked, now)
        local rewards = {}
        if type(profile) ~= "table" then return rewards end
        local day = math.floor(now / 86400)
        if type(profile.Daily) == "table" and profile.Daily.last ~= day then
            table.insert(rewards, {action = "ClaimDaily", key = "daily:" .. day})
        end
        if missionsUnlocked then
            for _, mission in pairs(profile.Missions and profile.Missions.list or {}) do
                if mission.id and not mission.claimed and (tonumber(mission.have) or 0) >= (tonumber(mission.need) or math.huge) then
                    table.insert(rewards, {action = "ClaimMission", id = mission.id, key = "mission:" .. tostring(mission.id)})
                end
            end
        end
        for _, kind in ipairs(config.CrashKinds or {}) do
            if (tonumber(profile.Index and profile.Index[kind.id]) or 0) > 0
                and not (profile.IndexClaimed and profile.IndexClaimed[kind.id]) then
                table.insert(rewards, {action = "ClaimIndexAll", key = "index"})
                break
            end
        end
        return rewards
    end
    task.spawn(function()
        local cooldown, claimed = {}, 0
        local state, config, unlocks, remote
        local lastResult = "waiting for earned rewards"
        while hub.alive do
            if cfg.autoClaim then
                local ok, err = pcall(function()
                    if not state or not remote then
                        local root = game.ReplicatedStorage:FindFirstChild("PlaneNG")
                        local remotes = game.ReplicatedStorage:FindFirstChild("PlaneNGRemotes")
                        if not root or not root:FindFirstChild("Client") or not remotes then return end
                        state = require(root.Client.State)
                        config = require(root.Config)
                        unlocks = require(root.Client.Unlocks)
                        remote = remotes:FindFirstChild("Meta")
                    end
                    if not state.Profile or not remote then return end
                    local rewards = readyRewards(state.Profile, config, unlocks.Has("Missions", state.Profile),
                        workspace:GetServerTimeNow())
                    for _, reward in ipairs(rewards) do
                        if not hub.alive or not cfg.autoClaim then break end
                        if os.clock() >= (cooldown[reward.key] or 0) then
                            cooldown[reward.key] = os.clock() + 30
                            local accepted, reason
                            if reward.id then
                                accepted, reason = remote:InvokeServer(reward.action, reward.id)
                            else
                                accepted, reason = remote:InvokeServer(reward.action)
                            end
                            if accepted == true then
                                claimed += 1
                                lastResult = reward.action == "ClaimDaily" and "daily claimed"
                                    or reward.action == "ClaimMission" and "mission claimed" or "crash index claimed"
                            else lastResult = tostring(reason or "claim rejected") end
                            task.wait(0.5)
                        end
                    end
                    if hub.alive then
                        local gifts = state.Profile and state.Profile.Gifts
                        local xmas = type(gifts) == "table" and (" | Xmas: " .. tostring(gifts.step or 0) .. " rewards earned") or ""
                        rewardStatus:Set("Rewards: " .. claimed .. " claims — " .. lastResult .. xmas)
                    end
                end)
                if not ok and hub.alive then rewardStatus:Set("Rewards: " .. tostring(err)) end
            elseif hub.alive then rewardStatus:Set("Auto claim: off") end
            task.wait(5)
        end
    end)
    local function nextPlane(profile, config)
        config = config or planeConfig
        if not config or type(profile) ~= "table" or type(profile.Planes) ~= "table" then return nil end
        for _, id in ipairs(config.PlaneOrder) do
            local plane = config.Planes[id]
            if plane and not plane.robux and profile.Planes[id] == nil then return id, plane end
        end
    end
    task.spawn(function()
        local retryAt, pending, pendingUntil = 0, nil, 0
        while hub.alive do
            local message = "Auto buy: off"
            if cfg.autoBuy then
                local ok, err = pcall(function()
                    if not shopState or not shopRemote then
                        local root = game.ReplicatedStorage:FindFirstChild("PlaneNG")
                        local remotes = game.ReplicatedStorage:FindFirstChild("PlaneNGRemotes")
                        if not root or not root:FindFirstChild("Client") or not remotes then return end
                        planeConfig = require(root.Config)
                        shopState = require(root.Client.State)
                        shopRemote = remotes:FindFirstChild("Shop")
                    end
                    local profile = shopState.Profile
                    message = "Auto buy: loading"
                    if not profile or type(profile.Planes) ~= "table" or not shopRemote then return end
                    if pending then
                        if profile.Planes[pending] ~= nil then pending = nil
                        elseif os.clock() < pendingUntil then
                            message = "Auto buy: finishing purchase"
                            return
                        else pending = nil end
                    end
                    local id, plane = nextPlane(profile)
                    if not id then message = "Auto buy: all cash planes owned"; return end
                    local price, level = tonumber(plane.price), tonumber(plane.level) or 1
                    if not price or price < 0 then message = "Auto buy: price unavailable"; return end
                    if (tonumber(profile.Level) or 1) < level then
                        message = "Next: " .. plane.name .. " — requires level " .. level
                    elseif (tonumber(profile.Cash) or 0) < price then
                        message = "Next: " .. plane.name .. " — needs $" .. math.ceil(price - (tonumber(profile.Cash) or 0))
                    elseif os.clock() >= retryAt then
                        if not hub.alive or not cfg.autoBuy then return end
                        message = "Buying " .. plane.name
                        retryAt = os.clock() + 10
                        -- One request at a time; ownership must sync before advancing.
                        pending, pendingUntil = id, os.clock() + 15
                        local accepted, reason = shopRemote:InvokeServer("BuyPlane", id)
                        if not hub.alive then return end
                        if accepted == true then
                            message = "Bought " .. plane.name
                        else
                            pending = nil
                            message = "Auto buy: " .. tostring(reason or "purchase rejected")
                        end
                    else
                        message = "Auto buy: waiting before next purchase"
                    end
                end)
                if not ok then message = "Auto buy: " .. tostring(err) end
            end
            if hub.alive then buyStatus:Set(message) end
            task.wait(1)
        end
    end)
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
                    local enabled = cfg.collectibles
                    if enabled then
                        local name = balloon and "Balloon" or kind == "GiantPresent" and "Giant present" or "Present"
                        local distance = camera and (camera.CFrame.Position - part.Position).Magnitude
                        local text = name .. (distance and ("\n" .. math.floor(distance / 3.2 + 0.5) .. " m") or "")
                        self:Mark(model, part, text,
                            balloon and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(100, 255, 150),
                            cfg.mode ~= "Names", cfg.mode ~= "Highlights", seen)
                    end
                end
            end
        end
        local message = sky and ("Active collectibles: " .. balloons .. " balloons / " .. presents .. " presents")
            or "Collectibles: waiting for the game"
        if message ~= lastStatus then lastStatus = message; status:Set(message) end
    end
    hub.planeng = {config = cfg, nextPlane = nextPlane, readyRewards = readyRewards, crashIntoWater = crashIntoWater, findOcean = findOcean, oceanDivePose = oceanDivePose, autoCycle = autoCycle}
    save()
    hub:Update()
    tab:Select()
end

