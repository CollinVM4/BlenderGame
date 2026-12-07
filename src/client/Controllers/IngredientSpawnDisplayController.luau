--!strict
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared
local TimerOrigin = require(Shared.IngredientRespawnTimerOrigin)
local BillboardStyle = require(Shared.WorldBillboardStyle)
local RipenessStyle = require(Shared.Constants.RipenessPresentation)
local RadialProgress = require(script.Parent.Parent.UI.RadialProgress)

local Controller = {}
local TAG = "IngredientSpawnDisplay"
local COUNTDOWN_DISTANCE = 240

local function createDisplay(anchor: Attachment, marker: BasePart): ((Vector3?, number) -> (), () -> ())
    local countdown = Instance.new("BillboardGui")
    countdown.Name = "RespawnCountdown"
    BillboardStyle.ApplyBillboard(countdown, {
        PixelSize = Vector2.new(64, 46),
        MaxDistance = COUNTDOWN_DISTANCE,
        AlwaysOnTop = false,
    })
    countdown.Enabled = false

    local label = Instance.new("TextLabel")
    label.Name = "Seconds"
    BillboardStyle.ApplyText(label, { TextSize = 26, TextScaled = false })
    label.Size = UDim2.new(1, 0, 0, 30)
    label.Font = Enum.Font.FredokaOne
    label.TextWrapped = false
    label.Text = ""
    label.TextStrokeTransparency = 1
    label.Parent = countdown

    local outline = Instance.new("UIStroke")
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    outline.Color = Color3.new(0, 0, 0)
    outline.Thickness = 2
    outline.Parent = label

    local ticker = Instance.new("Frame")
    ticker.Name = "RespawnTicker"
    ticker.AnchorPoint = Vector2.new(0.5, 0)
    ticker.Position = UDim2.new(0.5, 0, 0, 30)
    ticker.Size = UDim2.fromOffset(16, 16)
    ticker.BackgroundTransparency = 1
    ticker.Parent = countdown
    local progress = RadialProgress.Create(ticker, RipenessStyle.IndicatorGold, Color3.fromRGB(58, 68, 62))
    countdown.Parent = anchor

    local function update(cameraPosition: Vector3?, now: number)
        local deadline = anchor:GetAttribute("RespawnAt")
        if not cameraPosition or typeof(deadline) ~= "number" or deadline <= 0 then
            countdown.Enabled = false
            return
        end

        local origin, offset = TimerOrigin.Resolve(marker)
        local position = if origin:IsA("Attachment") then origin.WorldPosition else marker.Position
        if (cameraPosition - (position + offset)).Magnitude <= COUNTDOWN_DISTANCE then
            if countdown.Adornee ~= origin then
                countdown.Adornee = origin
            end
            if countdown.StudsOffsetWorldSpace ~= offset then
                countdown.StudsOffsetWorldSpace = offset
            end
            local remaining = math.max(0, deadline - now)
            local text = tostring(math.ceil(remaining))
            if label.Text ~= text then
                label.Text = text
            end
            local duration = anchor:GetAttribute("RespawnDuration")
            ticker.Visible = typeof(duration) == "number" and duration > 0
            if typeof(duration) == "number" and duration > 0 then
                RadialProgress.SetProgress(progress, 1 - remaining / duration)
            end
            countdown.Enabled = true
        else
            countdown.Enabled = false
        end
    end

    return update, function()
        countdown:Destroy()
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
