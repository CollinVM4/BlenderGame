--!strict
local Players = game:GetService("Players")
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
local COUNTDOWN_WIDTH = 64
local COUNTDOWN_HEIGHT = 46

type Display = {
    Root: Frame,
    Update: (Camera?, number) -> number?,
    Distance: number,
    Order: number,
}

local function createDisplay(
    anchor: Attachment,
    marker: BasePart,
    overlay: ScreenGui,
    player: Player
): (Frame, (Camera?, number) -> number?)
    local countdown = Instance.new("Frame")
    countdown.Name = "RespawnCountdown"
    countdown.Size = UDim2.fromOffset(COUNTDOWN_WIDTH, COUNTDOWN_HEIGHT)
    countdown.AnchorPoint = Vector2.new(0.5, 0.5)
    countdown.BackgroundTransparency = 1
    countdown.Visible = false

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
    countdown.Parent = overlay

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local nextOcclusionCheck = 0
    local unobstructed = false
    local function update(camera: Camera?, now: number): number?
        local deadline = anchor:GetAttribute("RespawnAt")
        if not camera or typeof(deadline) ~= "number" or deadline <= 0 then
            countdown.Visible = false
            nextOcclusionCheck = 0
            return nil
        end

        local origin, offset = TimerOrigin.Resolve(marker)
        local position = (if origin:IsA("Attachment") then origin.WorldPosition else marker.Position) + offset
        local cameraPosition = camera.CFrame.Position
        local direction = position - cameraPosition
        local point, onScreen = camera:WorldToScreenPoint(position)
        local distance = direction.Magnitude
        if distance > COUNTDOWN_DISTANCE or not onScreen or point.Z <= 0 then
            countdown.Visible = false
            nextOcclusionCheck = 0
            return nil
        end

        if now >= nextOcclusionCheck then
            nextOcclusionCheck = now + 0.1
            local character = player.Character
            rayParams.FilterDescendantsInstances = if character then { marker, character } else { marker }
            unobstructed = workspace:Raycast(cameraPosition, direction, rayParams) == nil
            if unobstructed then
                local remaining = math.max(0, deadline - now)
                label.Text = tostring(math.ceil(remaining))
                local duration = anchor:GetAttribute("RespawnDuration")
                ticker.Visible = typeof(duration) == "number" and duration > 0
                if typeof(duration) == "number" and duration > 0 then
                    RadialProgress.SetProgress(progress, 1 - remaining / duration)
                end
            end
        end

        if not unobstructed then
            countdown.Visible = false
            return nil
        end

        countdown.Position = UDim2.fromOffset(math.round(point.X), math.round(point.Y))
        return distance
    end

    return countdown, update
end

function Controller.Init()
    local player = Players.LocalPlayer
    local overlay = Instance.new("ScreenGui")
    overlay.Name = "IngredientRespawnTimers"
    overlay.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
    overlay.ResetOnSpawn = false
    overlay.Parent = player:WaitForChild("PlayerGui")

    local displays: { [Instance]: Display } = {}
    local candidates: { Display } = {}
    local shown: { Frame } = {}
    local order = 0
    local function add(instance: Instance)
        local marker = instance.Parent
        if displays[instance] or not instance:IsA("Attachment") or not marker or not marker:IsA("BasePart") then
            return
        end
        if not TimerOrigin.ShouldDisplay(marker) then
            return
        end
        local root, update = createDisplay(instance, marker, overlay, player)
        order += 1
        displays[instance] = { Root = root, Update = update, Distance = math.huge, Order = order }
    end

    CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
    CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
        local display = displays[instance]
        if display then
            displays[instance] = nil
            display.Root:Destroy()
        end
    end)
    for _, instance in CollectionService:GetTagged(TAG) do
        add(instance)
    end

    RunService:BindToRenderStep("IngredientRespawnTimers", Enum.RenderPriority.Camera.Value + 1, function()
        local camera = workspace.CurrentCamera
        local now = workspace:GetServerTimeNow()
        table.clear(candidates)
        table.clear(shown)
        for _, display in displays do
            local distance = display.Update(camera, now)
            if distance then
                display.Distance = distance
                table.insert(candidates, display)
            end
        end

        -- When markers converge on screen, overlapping digits can look like one larger label.
        table.sort(candidates, function(a, b)
            if a.Distance == b.Distance then
                return a.Order < b.Order
            end
            return a.Distance < b.Distance
        end)
        for _, display in candidates do
            local root = display.Root
            local position = root.Position
            local visible = true
            for _, other in shown do
                local otherPosition = other.Position
                if
                    math.abs(position.X.Offset - otherPosition.X.Offset) < COUNTDOWN_WIDTH
                    and math.abs(position.Y.Offset - otherPosition.Y.Offset) < COUNTDOWN_HEIGHT
                then
                    visible = false
                    break
                end
            end
            root.Visible = visible
            if visible then
                table.insert(shown, root)
            end
        end
    end)
end

return Controller
