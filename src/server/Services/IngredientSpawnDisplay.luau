--!strict
local CollectionService = game:GetService("CollectionService")

local IngredientSpawnDisplay = {}

function IngredientSpawnDisplay.Create(marker: BasePart, rarity: string?, spawnOffset: Vector3): Attachment
    local display = Instance.new("Attachment")
    display.Name = "IngredientSpawnDisplay"
    display.Position = Vector3.new(spawnOffset.X, marker.Size.Y / 2 + 0.08, spawnOffset.Z)
    display:SetAttribute("RespawnAt", 0)
    display:SetAttribute("Rarity", rarity or "Common")
    display:SetAttribute("CountdownHeight", spawnOffset.Y - display.Position.Y)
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
