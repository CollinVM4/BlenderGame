local origin = loadModule("IngredientRespawnTimerOrigin")
local marker = instance("Part")
marker.Name = "Ingredient Marker"
marker.Size = vec(8, 2, 4)

local target, offset = origin.Resolve(marker)
check(target == marker and offset.Y == 4, "upright fallback clears the top of the marker")

marker.CFrame = frame(0, 0, 0)
marker.CFrame.RightVector = vec(0, 1, 0)
marker.CFrame.UpVector = vec(1, 0, 0)
target, offset = origin.Resolve(marker)
check(
    target == marker and offset.X == 0 and offset.Y == 7 and offset.Z == 0,
    "sideways fallback points up in world space"
)

marker.CFrame.UpVector = vec(0, -1, 0)
marker.CFrame.RightVector = vec(-1, 0, 0)
target, offset = origin.Resolve(marker)
check(target == marker and offset.Y == 4, "upside-down fallback still clears the top")

local unrelated = instance("Attachment")
unrelated.Name, unrelated.Parent = "PickupAttachment", marker
local malformed = instance("Folder")
malformed.Name, malformed.Parent = "RespawnTimerAttachment", marker
target, offset = origin.Resolve(marker)
check(target == marker and offset.Y == 4, "fallback ignores unrelated and malformed children")
malformed:Destroy()

local authored = instance("Attachment")
authored.Name, authored.Parent = "RespawnTimerAttachment", marker
target, offset = origin.Resolve(marker)
check(target == authored and offset.Magnitude == 0, "timer uses the authored attachment without an added offset")
authored:Destroy()
target, offset = origin.Resolve(marker)
check(target == marker and offset.Y == 4, "removing the attachment restores fallback")

local bunoid = instance("Model")
bunoid.Name = "BunoidSpawner"
marker.Parent = bunoid
for _, id in { "Apple", "Green_Apple" } do
    marker:SetAttribute("IngredientId", id)
    check(not origin.ShouldDisplay(marker), "BunoidSpawner hides the " .. id .. " countdown")
end
marker:SetAttribute("IngredientId", "Banana")
check(origin.ShouldDisplay(marker), "other BunoidSpawner ingredients still show the countdown")
marker.Parent = workspaceFake
marker.Name = "Bunoid Spawner"
marker:SetAttribute("IngredientId", "Apple")
check(not origin.ShouldDisplay(marker), "directly named Bunoid spawner hides its Apple countdown")
marker.Name = "Orchard"
check(origin.ShouldDisplay(marker), "other Apple spawners still show the countdown")

-- Exercise the actual overlay with screen projection and world occlusion doubles.
env.Enum.ScreenInsets = { CoreUISafeInsets = "CoreUISafeInsets" }
env.Enum.RenderPriority = { Camera = { Value = 200 } }
env.UDim2.new = function(xs, xo, ys, yo)
    return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } }
end
UDim = {
    new = function()
        return {}
    end,
}
NumberSequence = {
    new = function(points)
        return points
    end,
}
NumberSequenceKeypoint = {
    new = function()
        return {}
    end,
}
shared.IngredientRespawnTimerOrigin = "IngredientRespawnTimerOrigin"
local gui = instance("PlayerGui")
services.Players.LocalPlayer = {
    WaitForChild = function(_, name)
        assert(name == "PlayerGui")
        return gui
    end,
}
local render
services.RunService.BindToRenderStep = function(_, _, _, callback)
    render = callback
end
local added, removed = signal(), signal()
services.CollectionService.GetInstanceAddedSignal = function()
    return added
end
services.CollectionService.GetInstanceRemovedSignal = function()
    return removed
end
local camera = {
    CFrame = frame(0, 0, 20),
    WorldToScreenPoint = function(self, position)
        return vec(position.X + 400, position.Y + 200, self.CFrame.Position.Z), true
    end,
}
workspaceFake.CurrentCamera = camera
local obstructed = false
workspaceFake.Raycast = function()
    return if obstructed then {} else nil
end
local function display(forMarker)
    local anchor = instance("Attachment")
    anchor.Parent = forMarker
    anchor:SetAttribute("RespawnAt", now + 10)
    anchor:SetAttribute("RespawnDuration", 10)
    services.CollectionService:AddTag(anchor, "IngredientSpawnDisplay")
    added:Fire(anchor)
    return anchor
end
loadModule("IngredientSpawnDisplayController").Init()
local overlay = gui:FindFirstChild("IngredientRespawnTimers")
local anchor = display(marker)
render()
local countdown = overlay:FindFirstChild("RespawnCountdown")
local digits = countdown:FindFirstChild("Seconds")
check(countdown.Visible and digits.Text == "10", "visible countdown is drawn by the screen overlay")
local size, initialPosition = countdown.Size, countdown.Position.X.Offset
camera.CFrame = frame(0, 0, 70)
camera.WorldToScreenPoint = function()
    return vec(460, 220, 70), true
end
now += 0.2
render()
check(
    countdown.Position.X.Offset ~= initialPosition
        and countdown.Size == size
        and countdown.Size.X.Scale == 0
        and digits.TextSize == 26
        and digits.TextScaled == false,
    "camera zoom changes screen position while keeping frame and digits at fixed pixel dimensions"
)
local ticker = countdown:FindFirstChild("RespawnTicker")
check(ticker.Size.X.Offset == 16 and ticker.Size.Y.Offset == 16, "radial retains its fixed pixel dimensions")

local neighbor = instance("Part")
neighbor.Name, neighbor.Parent = "Neighbor", workspaceFake
neighbor.Position = vec(0, 0, 10)
local neighborAnchor = display(neighbor)
local neighborCountdown = overlay:GetChildren()[2]
render()
check(neighborCountdown.Visible and not countdown.Visible, "overlapping timers give the nearer marker priority")

camera.WorldToScreenPoint = function(_, position)
    return vec(460 + position.Z * 8, 220, 70), true
end
render()
check(countdown.Visible and neighborCountdown.Visible, "both fixed-size timers return when their projections separate")
removed:Fire(neighborAnchor)

camera.CFrame = frame(0, 0, 241)
render()
check(not countdown.Visible, "countdown is culled beyond its draw distance")
camera.CFrame = frame(0, 0, 70)
obstructed = true
render()
check(not countdown.Visible, "world geometry still occludes the countdown")
local hiddenMarker = instance("Part")
hiddenMarker.Name, hiddenMarker.Parent = "GreenAppleSpot", bunoid
hiddenMarker:SetAttribute("IngredientId", "Green_Apple")
display(hiddenMarker)
check(#overlay:GetChildren() == 1, "BunoidSpawner apples never create timer UI")
removed:Fire(anchor)
check(countdown.Destroyed, "unloading a marker cleans up its screen-space view")
