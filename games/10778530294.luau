-- FPV Simulator: universe 10778530294.
return function(ui)
    local Players = game:GetService("Players")
    local tab = ui.functions
    local folder = ui:CreateFolder(tab, "Drone stuff", "droneFolderOpen")
    folder:Add(tab:CreateToggle({name = "Drone highlights", value = ui.options.drones,
        callback = function(v) ui.options.drones = v end}))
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
    ui:Update()
end

