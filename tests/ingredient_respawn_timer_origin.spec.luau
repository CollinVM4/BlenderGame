local origin = loadModule("IngredientRespawnTimerOrigin")
local marker = instance("Part")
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
