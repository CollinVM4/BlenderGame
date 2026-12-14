--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Muncher = {}

function Muncher.Create(): Model
    local model = Instance.new("Model")
    model.Name = "StorageMuncher"
    local sphere = Instance.new("Part")
    sphere.Name = "Sphere"
    sphere.Shape = Enum.PartType.Ball
    sphere.Size = Vector3.new(2.6, 2.6, 2.6)
    sphere.Color = Color3.fromRGB(108, 185, 255)
    sphere.Material = Enum.Material.SmoothPlastic
    sphere.Anchored = true
    sphere.CanCollide = false
    sphere.CanTouch = false
    sphere.CanQuery = false
    sphere.CFrame = CFrame.new()
    sphere.Parent = model
    model.PrimaryPart = sphere
    return model
end

function Muncher.Start()
    local models: { [Player]: Model } = {}
    local function clear(player: Player)
        if models[player] then
            models[player]:Destroy()
            models[player] = nil
        end
    end
    Players.PlayerRemoving:Connect(clear)
    RunService.RenderStepped:Connect(function(dt)
        for _, player in Players:GetPlayers() do
            local character = player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not root or not root:IsA("BasePart") or (tonumber(player:GetAttribute("PetSlots")) or 0) == 0 then
                clear(player)
                continue
            end
            local loaded = (tonumber(player:GetAttribute("HelperCount")) or 0) > 0
            local bob = if loaded then 0 else 0.1 * math.sin(os.clock() * 5)
            local target = root.CFrame * CFrame.new(2.7, -1.38 + bob, 2.4)
            local model = models[player]
            if not model then
                model = Muncher.Create()
                model:PivotTo(target)
                model.Parent = workspace
                models[player] = model
            end
            local current = model:GetPivot()
            model:PivotTo(
                if loaded or (current.Position - target.Position).Magnitude > 12
                    then target
                    else current:Lerp(target, 1 - math.exp(-14 * dt))
            )
        end
    end)
end
return Muncher
