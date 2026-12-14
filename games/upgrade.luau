-- +1 UPGRADE PER KILL: custom entity combat and ESP.
return function(hub)
    local Players = game:GetService("Players")
    local player = Players.LocalPlayer
    local client = player.PlayerScripts:WaitForChild("Client", 10)
    assert(client, "Game client unavailable")
    local Controller = require(client.Controller)
    local Views = require(client.Views)
    local shared = game.ReplicatedStorage.Shared
    local Config = require(shared.Config)
    local World = require(shared.World)
    local Blocks = require(shared.Blocks)
    local Items = require(shared.Items)
    local HttpService = game:GetService("HttpService")
    -- Game module callbacks cannot edit descendants of CoreGui in this client.
    hub.gui.Parent = player:WaitForChild("PlayerGui")
    hub.gui.ResetOnSpawn = false
    hub.window.screenGui.Parent = player.PlayerGui
    hub.window.screenGui.ResetOnSpawn = false
    local CameraCtl = require(client.CameraCtl)
    local Physics = require(shared.Physics)
    local cfg = {enabled = false, range = 3, players = true, bots = true,
        thirdPerson = false, cameraDistance = 4, rotate = true,
        autoHeal = false, healHealth = 70, healCooldown = 5,
        autoBattlePass = false, autoRewards = false, antiVoid = false}
    local path = "Saase hub/10776896401.main.json"
    pcall(function()
        local saved = HttpService:JSONDecode(readfile(path))
        for key, default in cfg do
            if typeof(saved[key]) == typeof(default) then cfg[key] = saved[key] end
        end
    end)
    cfg.range = math.clamp(cfg.range, 1, Config.REACH_ENTITY)
    cfg.cameraDistance = math.clamp(cfg.cameraDistance, 2, 10)
    cfg.healHealth = math.clamp(cfg.healHealth, 10, 95)
    cfg.healCooldown = math.clamp(cfg.healCooldown, 2, 15)
    local function save()
        pcall(function() writefile(path, HttpService:JSONEncode(cfg)) end)
    end
    local main = hub:CreateFunctionTab("Main", "swords")
    local status = main:CreateText({text = "Kill aura: off"})
    main:CreateToggle({name = "Kill aura", value = cfg.enabled, callback = function(value)
        cfg.enabled = value; save()
    end})
    main:CreateSlider({name = "Aura range (blocks)", range = {1, Config.REACH_ENTITY},
        increment = 0.1, value = cfg.range, callback = function(value) cfg.range = value; save() end})
    main:CreateText({text = "Attack speed: maximum (one attack per frame while a target is in range)."})
    main:CreateToggle({name = "Target players", value = cfg.players, callback = function(value)
        cfg.players = value; save()
    end})
    main:CreateToggle({name = "Target bots", value = cfg.bots, callback = function(value)
        cfg.bots = value; save()
    end})
    main:CreateToggle({name = "Face aura target (keep camera free)", value = cfg.rotate, callback = function(value)
        cfg.rotate = value; save()
    end})
    main:CreateText({text = "Attacks nearby enemies in every direction with your selected item. Range uses game blocks. Walls and teammates are excluded."})
    local misc = hub:CreateFunctionTab("Misc", "settings")
    misc:CreateButton({name = "Save settings", callback = function()
        save(); hub:SaveConfig(); hub:Notify("Settings saved")
    end})
    misc:CreateText({text = "Settings also save automatically whenever you change a control."})
    misc:CreateToggle({name = "Anti-void", value = cfg.antiVoid, callback = function(value)
        cfg.antiVoid = value; save()
    end})
    local voidStatus = misc:CreateText({text = "Anti-void: off"})
    local originalCompute = CameraCtl.compute
    local originalMode = CameraCtl.mode
    local cameraActive = false
    local function applyCamera()
        if cfg.thirdPerson and not CameraCtl.lobby then
            CameraCtl.mode = 1
            cameraActive = true
        elseif cameraActive then
            CameraCtl.mode = originalMode
            cameraActive = false
        end
    end
    misc:CreateToggle({name = "Third person", value = cfg.thirdPerson, callback = function(value)
        cfg.thirdPerson = value; applyCamera(); save()
    end})
    misc:CreateSlider({name = "Camera distance (blocks)", range = {2, 10}, increment = 0.5,
        value = cfg.cameraDistance, callback = function(value) cfg.cameraDistance = value; save() end})
    misc:CreateToggle({name = "Auto eat / heal", value = cfg.autoHeal, callback = function(value)
        cfg.autoHeal = value; save()
    end})
    misc:CreateSlider({name = "Heal below health (%)", range = {10, 95}, increment = 5,
        value = cfg.healHealth, callback = function(value) cfg.healHealth = value; save() end})
    misc:CreateSlider({name = "Heal cooldown (seconds)", range = {2, 15}, increment = 1,
        value = cfg.healCooldown, callback = function(value) cfg.healCooldown = value; save() end})
    local healStatus = misc:CreateText({text = "Auto heal: off"})
    misc:CreateToggle({name = "Auto-claim battle pass", value = cfg.autoBattlePass, callback = function(value)
        cfg.autoBattlePass = value; save()
    end})
    misc:CreateToggle({name = "Auto-claim rewards", value = cfg.autoRewards, callback = function(value)
        cfg.autoRewards = value; save()
    end})
    local claimStatus = misc:CreateText({text = "Auto-claim: off"})
    misc:CreateText({text = "Auto heal uses Golden Heads, Golden Fruit or God Apples from your hotbar and returns to your previous slot. Rewards include ready playtime rewards, weekly achievements and daily tasks."})
    local function computeCamera(controller, alpha, previous)
        applyCamera()
        local cf, fov, water, lava = originalCompute(controller, alpha, previous)
        if cfg.thirdPerson and not CameraCtl.lobby then
            local phys = controller.phys
            local x = previous.x + (phys.x - previous.x) * alpha
            local y = previous.eye + (phys.y + Config.EYE_HEIGHT - previous.eye) * alpha
            local z = previous.z + (phys.z - previous.z) * alpha
            local dx, dy, dz = Physics.look(phys.yaw, phys.pitch)
            dx, dy, dz = -dx, -dy, -dz
            local distance = cfg.cameraDistance
            for _, offset in ipairs({Vector3.zero, Vector3.new(0.1, 0.1, 0.1),
                Vector3.new(-0.1, -0.1, -0.1)}) do
                local hit = World.raycast(x + offset.X, y + offset.Y, z + offset.Z,
                    dx, dy, dz, distance, function(id)
                        local block = Blocks.get(id)
                        return block.solid and not block.invisible
                    end)
                if hit then distance = math.min(distance, math.max(0.1, hit.dist - 0.15)) end
            end
            local eye = Vector3.new(x, y, z) * Config.BS
            cf = CFrame.lookAt(eye + Vector3.new(dx, dy, dz) * distance * Config.BS, eye)
        end
        return cf, fov, water, lava
    end
    CameraCtl.compute = computeCamera
    applyCamera()
    local function enemy(v)
        if v.isLocal or not v.alive or not v.seen or v.mine or not v.folder or Views.teammate(v) then return false end
        if Views.allow and not Views.allow(v.id) then return false end
        local soloFor = v.folder:GetAttribute("SoloFor")
        if soloFor and soloFor ~= 0 and soloFor ~= player.UserId then return false end
        return true
    end
    local function choose()
        local ex, ey, ez = Controller.eye()
        local best, distance = nil, cfg.range
        for _, v in pairs(Views.list) do
            local kind = v.folder and v.folder:GetAttribute("Kind")
            if enemy(v) and not World.isSafeZone(v.x, v.y, v.z)
                and ((kind == "player" and cfg.players) or (kind == "bot" and cfg.bots)) then
                local scale = v.scale or 1
                local half = (v.boxW or 0.6) * scale / 2
                local tx = math.clamp(ex, v.x - half, v.x + half)
                local ty = math.clamp(ey, v.y, v.y + (v.boxH or 1.8) * scale)
                local tz = math.clamp(ez, v.z - half, v.z + half)
                local dx, dy, dz = tx - ex, ty - ey, tz - ez
                local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                if d <= distance then
                    local wall
                    if d > 0.001 then
                        wall = World.raycast(ex, ey, ez, dx / d, dy / d, dz / d, d, function(id)
                            local block = Blocks.get(id)
                            return block.solid and not block.invisible
                        end)
                    end
                    if not wall then best, distance = v, d end
                end
            end
        end
        return best
    end
    local Net = require(shared.Net)
    local originalPackMove, originalTickView = Net.packMove, Views.tickView
    local rotationTarget
    local function inLobby()
        local phys = Controller.phys
        return CameraCtl.lobby or World.isSafeZone(phys.x, phys.y, phys.z)
    end
    local safeGround, safeTp, safeEntity, nextRescue = nil, nil, nil, 0
    local recovery
    local rescues = 0
    local function solid(id)
        local block = Blocks.get(id)
        return block.solid and not block.invisible and id ~= Blocks.LAVA and id ~= Blocks.WATER
    end
    local function supported(x, y, z)
        -- Require support under the whole footprint so the return point is inside the edge.
        for _, offset in ipairs({Vector2.zero, Vector2.new(0.35, 0.35),
            Vector2.new(-0.35, 0.35), Vector2.new(0.35, -0.35), Vector2.new(-0.35, -0.35)}) do
            local hit = World.raycast(x + offset.X, y + 0.1, z + offset.Y, 0, -1, 0, 0.4, solid)
            if not hit then return false end
        end
        for _, height in ipairs({0.2, 1, 1.7}) do
            if solid(World.get(math.floor(x), math.floor(y + height), math.floor(z))) then return false end
        end
        return true
    end
    local function updateVoid(now, advance)
        local phys = Controller.phys
        local entity = Views.localId
        if not Controller.alive or safeTp ~= Controller.tpSeq or safeEntity ~= entity then
            safeGround = nil
            recovery = nil
            safeTp, safeEntity = Controller.tpSeq, entity
        end
        if not cfg.antiVoid or not Controller.alive then recovery = nil; return end
        if recovery then
            if not advance then return end
            if not supported(recovery.ground.X, recovery.ground.Y, recovery.ground.Z) then
                recovery, safeGround = nil, nil
                return
            end
            local ground = recovery.ground
            local top = ground.Y + 0.6
            local position = recovery.position
            local goal
            if recovery.phase == "up" then
                goal = Vector3.new(position.X, top, position.Z)
            elseif recovery.phase == "back" then
                goal = Vector3.new(ground.X, top, ground.Z)
            else
                goal = ground + Vector3.new(0, 0.05, 0)
            end
            local delta = goal - position
            -- One short instant move per outgoing game tick, rather than a large teleport.
            if delta.Magnitude <= 0.65 then
                position = goal
                if recovery.phase == "up" then recovery.phase = "back"
                elseif recovery.phase == "back" then recovery.phase = "land"
                else
                    recovery.settle += 1
                    if recovery.settle >= 8 then
                        recovery = nil
                        nextRescue = now + 0.25
                        rescues += 1
                    end
                end
            else
                position += delta.Unit * 0.65
            end
            if recovery then recovery.position = position end
            phys.x, phys.y, phys.z = position.X, position.Y, position.Z
            phys.mx, phys.my, phys.mz = 0, 0, 0
            phys.fallDistance = 0
            phys.onGround = false
            Controller.teleported = true
            return
        end
        if phys.onGround and not phys.inLava and not phys.inWater and supported(phys.x, phys.y, phys.z) then
            safeGround = Vector3.new(phys.x, phys.y, phys.z)
            return
        end
        if not safeGround or now < nextRescue or phys.my >= 0
            or phys.y > safeGround.Y - 1.5 then return end
        -- A normal jump/drop onto a lower part of the map must remain possible.
        local floor = World.raycast(phys.x, phys.y + 0.1, phys.z, 0, -1, 0,
            math.max(1, phys.y - Config.VOID_Y + 1), solid)
        if floor then return end
        if not supported(safeGround.X, safeGround.Y, safeGround.Z) then
            safeGround = nil
            return
        end
        if Controller.carts and Controller.carts.riding then Controller.carts.dismount(phys, false) end
        recovery = {ground = safeGround, position = Vector3.new(phys.x, phys.y, phys.z),
            phase = "up", settle = 0}
        if advance then updateVoid(now, true) end
    end
    local healState, nextHeal = nil, 0
    local healItems = {"golden_head", "golden_apple", "god_apple"}
    local function finishHeal(restore)
        local state = healState
        if not state then return end
        healState = nil
        Controller.setKey("use", false)
        Controller.useOnce = false
        if Controller.using and Controller.using.id == state.id then Controller.stopUsing() end
        if restore and Controller.selected == state.slot then Controller.selectSlot(state.previous) end
    end
    local function updateHeal(now)
        if healState then
            local state = healState
            if not cfg.autoHeal or not Controller.alive or inLobby() or Controller.inputLocked
                or Controller.selected ~= state.slot then
                finishHeal(Controller.alive and Controller.selected == state.slot)
            elseif now - state.started > 4.5 or
                (now - state.started > 0.3 and not Controller.using) then
                finishHeal(true)
            end
            return
        end
        if not cfg.autoHeal or now < nextHeal or not Controller.alive or inLobby()
            or Controller.inputLocked or Controller.frozen or Controller.noClicks or Controller.using
            or Controller.keyDown("use") then return end
        local view = Views.get(Views.localId)
        local folder = view and view.folder
        local hp = folder and folder:GetAttribute("Health")
        local maxHp = folder and folder:GetAttribute("MaxHealth")
        if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0
            or hp <= 0 or hp / maxHp * 100 >= cfg.healHealth then return end
        for _, id in ipairs(healItems) do
            for slot = 1, 9 do
                local stack = Controller.hotbar[slot]
                if stack and stack.id == id and (stack.count or 0) > 0 then
                    local def = Items.get(id)
                    healState = {id = id, slot = slot, previous = Controller.selected, started = now}
                    nextHeal = now + cfg.healCooldown
                    Controller.selectSlot(slot)
                    if def.kind == "food" then
                        Controller.setKey("use", true)
                        Controller.useOnce = true
                        Controller.using = {ticks = 0, kind = "eat", id = id}
                    end
                    Controller.act("use", slot, Controller.phys.yaw, Controller.phys.pitch)
                    return
                end
            end
        end
    end
    local function active()
        return cfg.enabled and Controller.alive and not inLobby() and not Controller.inputLocked and not Controller.frozen
            and not Controller.noClicks and not recovery and not healState and not Controller.using and not Controller.holdingBlock()
    end
    local function rotation()
        rotationTarget = active() and cfg.rotate and choose() or nil
        if not rotationTarget then return nil end
        local ex, ey, ez = Controller.eye()
        local dx = rotationTarget.x - ex
        local dy = rotationTarget.y + 0.9 * (rotationTarget.scale or 1) - ey
        local dz = rotationTarget.z - ez
        local yaw = math.deg(math.atan2(dz, dx)) - 90
        local pitch = -math.deg(math.atan2(dy, math.sqrt(dx * dx + dz * dz)))
        return yaw, pitch
    end
    local function packMove(seq, tp, x, y, z, mx, my, mz, yaw, pitch, fall, flags)
        local recovering = recovery ~= nil
        updateVoid(os.clock(), true)
        if recovering or recovery then
            local phys = Controller.phys
            x, y, z = phys.x, phys.y, phys.z
            mx, my, mz, fall = 0, 0, 0, 0
        end
        local targetYaw, targetPitch = rotation()
        if targetYaw then yaw, pitch = targetYaw, targetPitch end
        return originalPackMove(seq, tp, x, y, z, mx, my, mz, yaw, pitch, fall, flags)
    end
    local function tickView(view, state)
        if view.isLocal and state then
            local yaw, pitch = rotation()
            if yaw then
                state = table.clone(state)
                state.yaw, state.pitch = yaw, pitch
            end
        end
        return originalTickView(view, state)
    end
    Net.packMove, Views.tickView = packMove, tickView
    hub.customPlayerESP = true
    hub.updateGame = function(self, seen)
        for _, v in pairs(Views.list) do
            if enemy(v) then
                local model = v.model and v.model.model
                local part = model and (model:FindFirstChild("Head") or model:FindFirstChildWhichIsA("BasePart", true))
                if part then
                    local lines = {}
                    local userId = v.folder:GetAttribute("UserId")
                    local p = userId and Players:GetPlayerByUserId(userId)
                    if self.options.names then
                        table.insert(lines, p and self:Name(p) or tostring(v.folder:GetAttribute("Name") or "Bot"))
                    end
                    if self.options.inventory then
                        -- This game replicates the held item, not other entities' full hotbars.
                        local held = v.folder:GetAttribute("Held")
                        if held and held ~= "" then
                            local def = Items.get(held)
                            table.insert(lines, "Holding: " .. tostring(def and def.name or held))
                        end
                    end
                    local isPlayer = v.folder:GetAttribute("Kind") == "player"
                    local color = isPlayer and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(255, 185, 60)
                    self:Mark(model, part, table.concat(lines, "\n"), color,
                        self.options.players, #lines > 0, seen)
                end
            end
        end
    end
    hub.playerTab:CreateText({text = "Custom entity ESP includes enemies and test bots. Inventory shows the replicated held item."})
    local metrics = {attacks = 0}
    local BattlePass = require(client.BattlePass)
    local Screens = require(client.Screens)
    local DailyTasks = require(shared.DailyTasks)
    local nextClaim = 0
    local function updateClaims(now)
        if now < nextClaim then return end
        nextClaim = now + 3
        local ok, err = pcall(function()
            if cfg.autoBattlePass and BattlePass.claimable() > 0 then
                Controller.act("battlepass", "all")
            end
            if cfg.autoRewards then
                local _, _, ready = Screens.rewardState()
                if ready > 0 then Controller.act("claim_reward") end
                if Screens.achReady() > 0 then Controller.act("claim_ach_all") end
                local claimed = DailyTasks.claimedSet(player:GetAttribute("TasksClaimed"))
                for _, task in ipairs(DailyTasks.decode(player:GetAttribute("Tasks"))) do
                    local def = DailyTasks.BY_ID[task.id]
                    if def and not claimed[task.id] and (task.n or 0) >= def.goal then
                        Controller.act("task_claim", task.id)
                    end
                end
            end
        end)
        claimStatus:Set(not ok and ("Auto-claim: " .. tostring(err)) or
            ((cfg.autoBattlePass or cfg.autoRewards) and "Auto-claim: watching ready rewards" or "Auto-claim: off"))
    end
    local lastStatus, engaged = 0, nil
    hub:Connect(game:GetService("RunService").Heartbeat, function()
        local now = os.clock()
        updateVoid(now)
        updateHeal(now)
        updateClaims(now)
        local target
        if active() then
            target = choose()
            if target then
                if player:GetAttribute("Solo") == true and engaged ~= target.id then
                    Controller.act("solo_engage")
                    engaged = target.id
                end
                Controller.swingItem()
                Controller.act("attack", target.id, Controller.selected, Controller.viewSnapTick)
                metrics.attacks += 1
            end
        end
        if now - lastStatus >= 0.25 then
            lastStatus = now
            voidStatus:Set(not cfg.antiVoid and "Anti-void: off" or
                ("Anti-void: " .. (recovery and "stepping back to the top" or (safeGround and "ready" or "waiting for safe ground")) .. " | returns: " .. rescues))
            healStatus:Set(not cfg.autoHeal and "Auto heal: off" or
                (healState and ("Auto heal: using " .. healState.id) or "Auto heal: watching health / healing hotbar items"))
            status:Set(not cfg.enabled and "Kill aura: off" or
                (inLobby() and "Kill aura: paused in lobby / safe zone" or
                ("Kill aura: " .. (target and tostring(target.folder:GetAttribute("Name") or target.id) or "waiting for nearby enemy"))))
        end
    end)
    local previousCleanup = hub.cleanupStuff
    hub.cleanupStuff = function()
        save()
        finishHeal(true)
        recovery = nil
        if CameraCtl.compute == computeCamera then CameraCtl.compute = originalCompute end
        if Net.packMove == packMove then Net.packMove = originalPackMove end
        if Views.tickView == tickView then Views.tickView = originalTickView end
        if cameraActive then CameraCtl.mode = originalMode end
        if previousCleanup then previousCleanup() end
    end
    hub.upgrade = {config = cfg, metrics = metrics, choose = choose, save = save,
        void = {update = updateVoid, state = function() return safeGround, rescues, recovery end,
            reset = function() safeGround, recovery = nil, nil end}}
    hub:Update()
    main:Select()
end

