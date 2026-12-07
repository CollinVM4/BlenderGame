--!strict
local CollectionService = game:GetService("CollectionService")

local IngredientSpawnDisplay = {}

-- Use the widest authored axis so both the pickups and their displays have room.
function IngredientSpawnDisplay.GetSlotOffset(marker: BasePart, index: number, count: number): Vector3
    local alongX = marker.Size.X >= marker.Size.Z
    local width = if alongX then marker.Size.X else marker.Size.Z
    local spacing = math.clamp(width * 0.55, 3.5, 5)
    local offset = (index - (count + 1) / 2) * spacing
    return if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)
end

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
