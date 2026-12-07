--!strict
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Style = require(script.Parent.Parent.UI.IngredientPickupPromptStyle)

local Controller = {}
local TAG = "IngredientSpawnDisplay"
local MAX_DISTANCE = 60

local function createDisplay(anchor: Attachment, marker: BasePart): ((Vector3?, number) -> (), () -> ())
    local rarity = anchor:GetAttribute("Rarity")
    local palette = (Style.RarityStyles :: any)[rarity] or Style.RarityStyles.Common
    local color = palette.TextColor
    local radius = math.clamp(math.min(marker.Size.X, marker.Size.Z) * 0.3, 0.65, 1.3)

    local countdown = Instance.new("BillboardGui")
    countdown.Name = "RespawnCountdown"
    countdown.Adornee = anchor
    countdown.Size = UDim2.fromOffset(64, 32)
    countdown.StudsOffsetWorldSpace = Vector3.yAxis * (anchor:GetAttribute("CountdownHeight") :: number)
    countdown.MaxDistance = MAX_DISTANCE
    countdown.Enabled = false
    countdown.Parent = anchor

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundColor3 = Color3.fromRGB(24, 22, 30)
    label.BackgroundTransparency = 0.15
    label.Font = Enum.Font.FredokaOne
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextSize = 22
    label.Parent = countdown

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 9)
    corner.Parent = label

    local border = Instance.new("UIStroke")
    border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    border.Color = color
    border.Transparency = 0.25
    border.Parent = label

    local ring = Instance.new("CylinderHandleAdornment")
    ring.Adornee = marker
    ring.CFrame = anchor.CFrame * CFrame.Angles(math.pi / 2, 0, 0)
    ring.Radius = radius
    ring.InnerRadius = radius * 0.81
    ring.Height = 0.055
    ring.Color3 = color
    ring.Transparency = 0.25
    ring.Visible = false
    ring.Parent = anchor

    local shine = Instance.new("PointLight")
    shine.Color = color
    shine.Brightness = 0.55
    shine.Range = 6
    shine.Enabled = false
    shine.Parent = anchor

    local sparkles = Instance.new("ParticleEmitter")
    sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    sparkles.Color = ColorSequence.new(color)
    sparkles.LightEmission = 0.8
    sparkles.Size = NumberSequence.new(0.16)
    sparkles.Transparency = NumberSequence.new(0.15, 1)
    sparkles.Lifetime = NumberRange.new(0.55, 0.9)
    sparkles.Speed = NumberRange.new(2.2, 3.3)
    sparkles.SpreadAngle = Vector2.new(24, 24)
    sparkles.Rate = 5
    sparkles.Enabled = false
    sparkles.Parent = anchor

    local function update(cameraPosition: Vector3?, now: number)
        local near = cameraPosition ~= nil and (cameraPosition - anchor.WorldPosition).Magnitude <= MAX_DISTANCE
        local deadline = anchor:GetAttribute("RespawnAt")
        local coolingDown = typeof(deadline) == "number"
        local stocked = near and not coolingDown
        if sparkles.Enabled ~= stocked then
            sparkles.Enabled = stocked
            if not stocked then
                sparkles:Clear()
            end
            ring.Visible = stocked
            shine.Enabled = stocked
        end
        if near and typeof(deadline) == "number" then
            local seconds = math.max(0, math.ceil(deadline - now))
            local text = ("%ds"):format(seconds)
            if label.Text ~= text then
                label.Text = text
            end
        end
        countdown.Enabled = near and coolingDown
    end

    return update,
        function()
            countdown:Destroy()
            ring:Destroy()
            shine:Destroy()
            sparkles:Destroy()
        end
end

function Controller.Init()
    local displays: { [Instance]: { Update: (Vector3?, number) -> (), Cleanup: () -> () } } = {}
    local function add(instance: Instance)
        local marker = instance.Parent
        if displays[instance] or not instance:IsA("Attachment") or not marker or not marker:IsA("BasePart") then
            return
        end
        local update, cleanup = createDisplay(instance, marker)
        displays[instance] = { Update = update, Cleanup = cleanup }
    end

    CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
    CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
        local display = displays[instance]
        if display then
            displays[instance] = nil
            display.Cleanup()
        end
    end)
    for _, instance in CollectionService:GetTagged(TAG) do
        add(instance)
    end

    local elapsed = 0
    RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.1 then
            return
        end
        elapsed = 0
        local camera = workspace.CurrentCamera
        local position = if camera then camera.CFrame.Position else nil
        local now = workspace:GetServerTimeNow()
        for _, display in displays do
            display.Update(position, now)
        end
    end)
end

return Controller
