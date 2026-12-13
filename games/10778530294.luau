-- FPV Simulator: universe 10778530294.
return function(ui)
    local Players = game:GetService("Players")
    local tab = ui.scripts
    tab:CreateSection({name = "FPV Simulator — Drone ESP"})
    tab:CreateToggle({name = "Active player drone ESP", value = ui.options.drones,
        callback = function(v) ui.options.drones = v end})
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
                        local name = owner and self:Name(owner) or ownerName or drone.Name
                        local payload = drone:GetAttribute("DronePayload")
                        self:Mark(drone, part, "Drone: " .. name .. (payload and ("\nPayload: " .. tostring(payload)) or ""),
                            Color3.fromRGB(255, 170, 60), true, true, seen)
                    end
                end
            end
        end
    end
    ui:Update()
end

