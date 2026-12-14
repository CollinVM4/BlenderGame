--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Muncher = {}

-- Pivot is the middle of the body. The flat pack supports the ingredient stack.
function Muncher.Create(): Model
    local model = Instance.new("Model")
    model.Name = "StorageMuncher"
    local orange = Color3.fromRGB(255, 150, 45)
    local ink = Color3.fromRGB(32, 27, 53)
    local cream = Color3.fromRGB(255, 238, 181)
    local blue = Color3.fromRGB(42, 137, 230)
    local function part(name: string, color: Color3, size: Vector3, at: Vector3, block: boolean?)
        local p = Instance.new("Part")
        p.Name = name
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.Material = Enum.Material.SmoothPlastic
        p.Shape = if block then Enum.PartType.Block else Enum.PartType.Ball
        p.Size = size
        p.Color = color
        p.Position = at
        p.Parent = model
    end
    local v = Vector3.new
    part("Body", orange, v(2.12, 1.92, 1.76), v(0, 0, 0))
    part("Mouth", ink, v(1.55, 0.83, 0.38), v(0, -0.19, -0.7))
    part("Tongue", Color3.fromRGB(255, 100, 120), v(0.78, 0.27, 0.17), v(0, -0.41, -0.83))
    for _, side in { -1, 1 } do
        part("Tooth", cream, v(0.22, 0.23, 0.14), v(side * 0.38, 0.03, -0.9), true)
        part("Eye", ink, v(0.19, 0.31, 0.2), v(side * 0.36, 0.4, -0.73))
        part("Glint", Color3.new(1, 1, 1), v(0.07, 0.08, 0.07), v(side * 0.36, 0.46, -0.82))
        part("Boot", ink, v(0.77, 0.54, 0.98), v(side * 0.54, -0.82, -0.1))
        part("Arm", orange, v(0.81, 1.02, 0.85), v(side * 1.03, 0.06, 0))
        part("Cuff", blue, v(0.79, 0.34, 0.82), v(side * 1.1, 0.47, 0))
        part("Fist", cream, v(0.76, 0.63, 0.77), v(side * 1.11, 0.78, 0))
    end
    part("Tray", blue, v(2.85, 0.17, 1.7), v(0, 1.12, 0), true)
    part("Rim", ink, v(2.91, 0.09, 1.76), v(0, 1.22, 0), true)
    model.WorldPivot = CFrame.new()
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
            local loaded = (tonumber(player:GetAttribute("CarryCount")) or 0)
                > (tonumber(player:GetAttribute("CarryCapacity")) or 3)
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
