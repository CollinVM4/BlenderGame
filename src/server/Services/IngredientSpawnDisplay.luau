--!strict
local CollectionService = game:GetService("CollectionService")

local IngredientSpawnDisplay = {}

function IngredientSpawnDisplay.Create(marker: BasePart, spawnOffset: Vector3): Attachment
    local display = Instance.new("Attachment")
    display.Name = "IngredientSpawnDisplay"
    display.Position = spawnOffset
    display.Parent = marker
    CollectionService:AddTag(display, "IngredientSpawnDisplay")
    return display
end

function IngredientSpawnDisplay.StartCooldown(display: Attachment, now: number, duration: number): number
    local deadline = now + duration
    display:SetAttribute("RespawnDuration", duration)
    display:SetAttribute("RespawnAt", deadline)
    return deadline
end

return IngredientSpawnDisplay
